#!/usr/bin/env python3
import copy
import json
import os
from pathlib import Path
import re
import shlex
import shutil
import subprocess
import sys
import tempfile


def workflow_json(path):
    return json.loads(subprocess.check_output(['yq', '-o=json', '.', str(path)], text=True))


def policy(workflow):
    assert set(workflow['jobs']) == {'update-dependencies', 'verify-main'}, 'maintenance publishes and verifies as two jobs'
    assert workflow['permissions'] == {'contents': 'read'}, 'workflow permissions must default to read-only contents'
    assert 'concurrency' not in workflow, 'concurrency belongs to the jobs, not the whole workflow'
    assert set(re.findall(r'secrets\.(\w+)', json.dumps(workflow))) == {'GH_TOKEN_FOR_UPDATES'}, 'maintenance reads no provider API key'
    dispatch = workflow['on']['workflow_dispatch']['inputs']['part']
    assert dispatch['default'] == 'all'
    assert set(dispatch['options']) == {'all', 'dependencies', 'catalogs'}
    assert [entry['cron'] for entry in workflow['on']['schedule']] == ['7,37 * * * *']
    maintenance = workflow['jobs']['update-dependencies']
    verify = workflow['jobs']['verify-main']
    assert maintenance['concurrency'] == {'group': 'update-dependencies', 'cancel-in-progress': False}
    assert maintenance['outputs']['published'] == '${{ steps.record_publication.outputs.published }}'
    assert maintenance['timeout-minutes'] >= sum(s.get('timeout-minutes', 0) for s in maintenance['steps']) + 30, 'job timeout leaves no cleanup budget'
    assert verify['needs'] == 'update-dependencies'
    assert verify['if'] == "always() && !cancelled() && needs.update-dependencies.outputs.published == 'true'"
    assert verify['runs-on'] == 'ubuntu-24.04'
    assert verify['timeout-minutes'] == 240
    assert verify['permissions'] == {'contents': 'read', 'issues': 'write'}
    assert verify['concurrency'] == {'group': 'update-dependencies-verify', 'cancel-in-progress': False}
    verify_step = next(s for s in verify['steps'] if s.get('id') == 'verify')
    assert verify_step['timeout-minutes'] == 210
    assert 'bash scripts/ci-update-verify dependencies "$RUNNER_TEMP/verify-logs"' in verify_step['run']
    report_step = next(s for s in verify['steps'] if s.get('id') == 'report')
    assert report_step['if'] == "failure() && steps.checkout.outcome == 'success'"
    assert 'bash scripts/ci-update-report "$RUNNER_TEMP/verify-logs"' in report_step['run']
    assert report_step['env']['GH_TOKEN'] == '${{ github.token }}'
    for job in workflow['jobs'].values():
        checkout = next(s for s in job['steps'] if s.get('uses', '').startswith('actions/checkout@'))
        assert checkout['with']['ref'] == 'main'
        assert checkout['with']['persist-credentials'] is False
        assert 'GH_TOKEN_FOR_UPDATES' not in json.dumps(job.get('env', {}))
    publish = '\n'.join(s.get('run', '') for s in maintenance['steps'] if s.get('id', '').startswith('publish_'))
    assert 'ci-update-verify' not in publish, 'publication runs no verification'
    assert 'failure_stage' not in json.dumps(maintenance), 'publication exposes no verification stage'


# Stubs expose only the external Git/Nix/GitHub boundary. All branch, rebase,
# commit and push effects below use real Git repositories.
STUB = r'''#!PYTHON
import json, os, pathlib, shutil, signal, subprocess, sys
root = pathlib.Path(os.environ['TEST_CONTROL'])
c = json.loads((root / 'control.json').read_text())
real_git = c['git']
args = sys.argv[1:]
name = pathlib.Path(sys.argv[0]).name

def git(*a, cwd=None, capture=True):
    return subprocess.check_output([real_git, *a], cwd=cwd, text=True, stderr=subprocess.DEVNULL).strip()

def event(kind, **data):
    with (root / 'events.jsonl').open('a') as f:
        f.write(json.dumps(dict(kind=kind, **data)) + '\n')

def count(name):
    p = root / name
    n = int(p.read_text()) + 1 if p.exists() else 1
    p.write_text(str(n))
    return n

def move_main(snapshot=False):
    other = c['other']
    subprocess.run([real_git, '-C', other, 'fetch', '-q', 'origin', 'main'], check=True)
    subprocess.run([real_git, '-C', other, 'checkout', '-qB', 'main', 'origin/main'], check=True)
    p = pathlib.Path(other, 'tracked.txt' if c.get('dependency_conflict') else 'home/h82/agents/synthetic-catalog.json' if snapshot else 'concurrent.txt')
    p.write_text('concurrent dependency\n' if c.get('dependency_conflict') else '{"data":[{"id":"other"}]}\n' if c.get('conflict') else '{"data":[{"id":"new"}]}\n' if snapshot else 'concurrent ' + str(count('moves')))
    subprocess.run([real_git, '-C', other, 'add', '.'], check=True)
    subprocess.run([real_git, '-C', other, 'commit', '-qm', 'concurrent main change'], check=True)
    subprocess.run([real_git, '-C', other, 'push', '-q', 'origin', 'main'], check=True)

if name == 'sudo':
    if c.get('fail_verify_setup') and count('sudo') == 3:
        sys.exit(1)
    sys.exit(0)
if name == 'gh':
    event('gh', args=args)
    if args[:2] == ['issue', 'list']:
        if c.get('issue_lookup_fail'): sys.exit(1)
        issues = [{'number': 3, 'title': 'unrelated issue'}]
        if c.get('existing_issue'):
            issues.append({'number': c.get('existing_issue_number', 7), 'title': 'chore(deps): main verification failed'})
        print(subprocess.check_output(['jq', '-r', args[args.index('--jq') + 1]], input=json.dumps(issues), text=True).strip())
    elif args[:2] in (['issue', 'create'], ['issue', 'edit']):
        body = pathlib.Path(args[args.index('--body-file') + 1]).read_text()
        if len(body) > 65536:
            raise SystemExit('GitHub issue body exceeds 65536 characters')
        (root / 'issue-body.md').write_text(body)
        if args[:2] == ['issue', 'create']:
            (root / 'issue-created').write_text(args[args.index('--title') + 1])
        else:
            (root / 'issue-edited').write_text(args[2])
    else:
        raise SystemExit('unexpected gh operation: ' + repr(args))
    sys.exit(0)
if name == 'git':
    command = list(args)
    while command and command[0] == '-c': command = command[2:]
    if command and command[0] == 'fetch':
        n = count('fetches')
        if n == c.get('move_fetch'): move_main(c.get('same_snapshot', False) or c.get('conflict', False))
    is_main_push = command and command[0] == 'push' and 'HEAD:refs/heads/main' in command
    if is_main_push:
        n = count('pushes')
        if n <= c.get('race_pushes', 0): move_main()
        head = git('rev-parse', 'HEAD')
        event('push-attempt', sha=head)
        assert os.environ.get('GIT_CONFIG_KEY_1') == 'core.hooksPath'
        assert os.environ.get('GIT_CONFIG_VALUE_1') == '/dev/null'
    result = subprocess.run([real_git, *args])
    if is_main_push and result.returncode == 0:
        if c.get('lost_push_response') == n:
            sys.exit(1)
        event('pushed', sha=head)
    sys.exit(result.returncode)
if name != 'nix': raise SystemExit('unknown stub: ' + name)
if args == ['eval', '--raw', '--inputs-from', '.', 'nixpkgs#codex.version']:
    print('0.177.4')
    sys.exit(0)
if args[:2] == ['flake', 'update']:
    event('dependency-update')
    if c.get('deps_change', True): pathlib.Path('tracked.txt').write_text('updated dependency\n')
    if c.get('deps_update_fail'):
        pathlib.Path('untracked-output').write_text('failed producer output')
        sys.exit(1)
    sys.exit(0)
if args[:2] == ['run', '.#agent-plugin-release']:
    # The plugin resolves to the tag the fixture already pins.
    print({'michael-denyer/pstack-claude': 'v0.9.176'}[args[args.index('--source') + 1]])
    sys.exit(0)
if args[:2] == ['run', '.#synthetic-models-watch']:
    event('synthetic-fetch')
    if c.get('catalog_change', True):
        pathlib.Path(args[args.index('--snapshot') + 1]).write_text('{"data":[{"id":"new"}]}\n')
    sys.exit(1 if c.get('catalog_fetch_fail') else 0)
if args and args[0] == 'run': sys.exit(0)
if args[:2] == ['eval', '--json']:
    group = args[2].removeprefix('.#')
    if c.get('eval_fail') == group:
        raise SystemExit('target discovery failed for ' + group)
    names = {'checks.x86_64-linux': ['light', 'host-a', 'host-b'], 'vmChecks': ['all', 'first', 'second']}[group]
    print(json.dumps(names))
    sys.exit(0)
if args and args[0] in ('fmt', 'flake', 'build'):
    scope = 'catalogs' if pathlib.Path.cwd().name == 'catalogs' else 'dependencies'
    if scope == 'catalogs':
        assert {a for a in args if a.startswith('.#')} == {'.#checks.x86_64-linux.synthetic-models-watch', '.#checks.x86_64-linux.pi'}, 'catalog verification targets changed'
    if scope == 'catalogs' or args[0] == 'fmt': count(scope + '-round')
    round = int((root / (scope + '-round')).read_text())
    event('verify', scope=scope, command=args[0], args=args, round=round, sha=git('rev-parse', 'HEAD'))
    if c.get('bounded_disk') and scope == 'dependencies':
        gib = 1024 ** 3
        closure = 12 * gib
        budget = 32 * gib
        if args[0] == 'flake' and '--no-build' not in args:
            print('No space left on device: aggregate flake check roots all closures')
            sys.exit(1)
        if args[0] == 'build':
            targets = [a for a in args if a.startswith('.#')]
            active = (5 if '.#vmChecks.all' in targets else len(targets)) * closure
            disk = root / 'disk-used'
            used = int(disk.read_text()) if disk.exists() else 0
            options = dict(zip(args, args[1:]))
            min_free = int(options.get('min-free', '0'))
            max_free = int(options.get('max-free', '0'))
            if min_free > 0 and budget - used - active < min_free and max_free > min_free:
                used = min(used, max(0, budget - max_free))
            if used + active > budget:
                print('No space left on device: completed closures were not reclaimed')
                sys.exit(1)
            if '--no-link' not in args:
                raise SystemExit('verification rooted completed closures')
            disk.write_text(str(used + active))
    if os.environ.get('GH_TOKEN_FOR_UPDATES'):
        event('secret-leak')
        sys.exit(95)
    if c.get('interrupt_verify') and args[0] == 'build' and '.#checks.x86_64-linux.host-b' in args:
        print('INTERRUPTED_TARGET_CONTEXT', flush=True)
        os.killpg(os.getpgrp(), signal.SIGKILL)
    print('verification ' + scope + ' ' + args[0] + ' round ' + str(round))
    if c.get('large_logs'):
        print('builder diagnostics ' * c.get('log_repeat', 6000))
    fail = c.get('verify_fail')
    if fail == scope or (scope == 'dependencies' and fail == args[0]): sys.exit(1)
    event('verified-command', scope=scope, command=args[0], sha=git('rev-parse', 'HEAD'))
    sys.exit(0)
raise SystemExit('unexpected nix arguments: ' + repr(args))
'''


class Fixture:
    def __init__(self, workflow, publisher, verifier, reporter, part='all', event='workflow_dispatch', **controls):
        self.temp = tempfile.TemporaryDirectory(prefix='update-workflow-')
        self.root = Path(self.temp.name)
        self.repo = self.root / 'checkout'
        self.origin = self.root / 'origin.git'
        self.other = self.root / 'other'
        self.control = self.root / 'control'
        self.control.mkdir()
        self.home = self.root / 'home'
        self.home.mkdir()
        self.git = shutil.which('git')
        self.env = dict(os.environ, HOME=str(self.home), XDG_CONFIG_HOME=str(self.home), GIT_CONFIG_NOSYSTEM='1', GIT_CONFIG_GLOBAL=str(self.home / '.gitconfig'))
        self.call('init', '-q', '--bare', str(self.origin))
        self.call('--git-dir', str(self.origin), 'symbolic-ref', 'HEAD', 'refs/heads/main')
        self.call('clone', '-q', str(self.origin), str(self.repo))
        self.configure(self.repo)
        self.call('-C', str(self.repo), 'checkout', '-qb', 'main')
        files = {
            'tracked.txt': 'base dependency\n',
            'flake.nix': '{\n  inputs.pstack-plugin.url = "github:michael-denyer/pstack-claude/v0.9.176";\n}\n',
            'home/h82/agents/synthetic-catalog.json': '{"data":[{"id":"old"}]}\n',
            'scripts/ci-update-publish': publisher,
            'scripts/ci-update-verify': verifier,
            'scripts/ci-update-report': reporter,
            # One privileged call, like the real script's first, keeps the
            # fail_verify_setup sudo count inside verify-main's setup step.
            'scripts/ci-make-nix-space': '#!/usr/bin/env bash\nsudo true\n',
        }
        for name, content in files.items():
            path = self.repo / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(content)
        for name in ('scripts/ci-update-publish', 'scripts/ci-update-verify', 'scripts/ci-update-report', 'scripts/ci-make-nix-space'):
            (self.repo / name).chmod(0o755)
        self.call('-C', str(self.repo), 'add', '.')
        self.call('-C', str(self.repo), 'commit', '-qm', 'fixture baseline')
        self.call('-C', str(self.repo), 'push', '-q', 'origin', 'main')
        self.base = self.call('-C', str(self.repo), 'rev-parse', 'HEAD').strip()
        self.call('clone', '-q', str(self.origin), str(self.other))
        self.configure(self.other)
        if controls.pop('feature_dispatch', False):
            self.call('-C', str(self.repo), 'checkout', '-qb', 'feature')
            (self.repo / 'feature.txt').write_text('must not publish')
            self.call('-C', str(self.repo), 'add', 'feature.txt')
            self.call('-C', str(self.repo), 'commit', '-qm', 'feature-only work')
        self.controls = dict(controls, git=self.git, other=str(self.other))
        (self.control / 'control.json').write_text(json.dumps(self.controls))
        self.bin = self.root / 'bin'
        self.bin.mkdir()
        for name in ('git', 'nix', 'gh', 'sudo'):
            path = self.bin / name
            path.write_text(STUB.replace('PYTHON', sys.executable, 1))
            path.chmod(0o755)
        self.env.update(
            PATH=str(self.bin) + os.pathsep + os.environ['PATH'],
            TEST_CONTROL=str(self.control),
            GITHUB_WORKSPACE=str(self.repo),
            RUNNER_TEMP=str(self.root / 'runner'),
            GITHUB_STEP_SUMMARY=str(self.root / 'summary'),
            GITHUB_SERVER_URL='https://github.com',
            GITHUB_REPOSITORY='example/dotfiles',
            GITHUB_RUN_ID='1729',
            GITHUB_RUN_ATTEMPT='1',
        )
        Path(self.env['RUNNER_TEMP']).mkdir()
        self.secrets = {'GH_TOKEN_FOR_UPDATES': 'fake-update-token'}
        if self.controls.get('missing_token'):
            del self.secrets['GH_TOKEN_FOR_UPDATES']
        self.workflow = workflow
        self.part = part
        self.event = event
        self.steps = {}
        self.job_steps = {}
        self.job_outputs = {}
        self.job_outcomes = {}
        self.jobs_run = []
        self.job_ok = True
        self.ok = True
        self.cancelled = False
        self.log = ''

    def call(self, *args):
        return subprocess.check_output([self.git, *args], env=self.env, text=True, stderr=subprocess.DEVNULL)

    def configure(self, repo):
        for key, value in [('user.name', 'Test'), ('user.email', 'test@example.invalid'), ('commit.gpgsign', 'false'), ('core.hooksPath', '/dev/null')]:
            self.call('-C', str(repo), 'config', key, value)

    def value(self, key):
        if key == 'inputs.part':
            return self.part
        if key == 'github.event_name':
            return self.event
        if key == 'github.token':
            return 'fake-read-token'
        if key == 'runner.temp':
            return self.env['RUNNER_TEMP']
        if key.startswith('secrets.'):
            return self.secrets.get(key.split('.')[1], '')
        if key.startswith('steps.'):
            _, step, *rest = key.split('.')
            item = self.steps.get(step, {'outcome': 'skipped', 'outputs': {}})
            if rest == ['outcome']:
                return item['outcome']
            if len(rest) == 2 and rest[0] == 'outputs':
                return item['outputs'].get(rest[1], '')
        if key.startswith('needs.'):
            _, job, kind, output = key.split('.')
            if kind == 'outputs':
                return self.job_outputs.get(job, {}).get(output, '')
        raise AssertionError('unknown Actions context: ' + key)

    def expression(self, expression):
        expression = expression.strip().removeprefix('${{').removesuffix('}}').strip()
        explicit_status = any(x in expression for x in ('cancelled()', 'success()', 'failure()', 'always()'))
        expression = expression.replace('!cancelled()', repr(not self.cancelled)).replace('cancelled()', repr(self.cancelled)).replace('always()', 'True').replace('success()', repr(self.job_ok)).replace('failure()', repr(not self.job_ok))
        expression = re.sub(r'\bneeds\.[\w-]+\.outputs\.[\w-]+\b', lambda m: repr(self.value(m[0])), expression)
        expression = re.sub(r'\b(?:steps\.[\w-]+\.(?:outputs\.[\w-]+|outcome)|inputs\.part|github\.(?:event_name|token)|runner\.temp|secrets\.[\w-]+)\b', lambda m: repr(self.value(m[0])), expression)
        expression = expression.replace('&&', ' and ').replace('||', ' or ')
        return bool(eval(expression, {'__builtins__': {}}, {})) and (explicit_status or self.job_ok)

    def expand(self, text):
        return re.sub(r'\$\{\{\s*(.*?)\s*\}\}', lambda m: self.value(m[1].strip()), str(text))

    def run_job(self, name, job):
        self.jobs_run.append(name)
        self.job_ok = True
        self.job_steps[name] = {}
        env = dict(self.env)
        env.update({key: self.expand(value) for key, value in job.get('env', {}).items()})
        for index, step in enumerate(job['steps']):
            step_id = step.get('id', str(index))
            if not self.expression(step.get('if', 'True')):
                item = {'outcome': 'skipped', 'outputs': {}}
                self.steps[step_id] = item
                self.job_steps[name][step_id] = item
                continue
            if 'uses' in step:
                if step['uses'].startswith('actions/checkout@'):
                    self.call('-C', str(self.repo), 'fetch', '-q', 'origin')
                    self.call('-C', str(self.repo), 'checkout', '-qB', step['with']['ref'], 'origin/main')
                elif not step['uses'].startswith('cachix/install-nix-action@'):
                    raise AssertionError('unhandled action: ' + step['uses'])
                item = {'outcome': 'success', 'outputs': {}}
                self.steps[step_id] = item
                self.job_steps[name][step_id] = item
                continue
            output = self.root / ('output-' + name + '-' + step_id)
            output.touch()
            step_env = dict(env, GITHUB_OUTPUT=str(output))
            step_env.update({key: self.expand(value) for key, value in step.get('env', {}).items()})
            cwd = self.expand(step.get('working-directory', str(self.repo)))
            result = subprocess.run(['bash', '--noprofile', '--norc', '-eo', 'pipefail', '-c', step['run']], cwd=cwd, env=step_env, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, start_new_session=True)
            self.log += '\n' + step.get('name', step_id) + ':\n' + result.stdout
            item = {'outcome': 'success' if result.returncode == 0 else 'failure', 'outputs': dict(line.split('=', 1) for line in output.read_text().splitlines() if '=' in line)}
            self.steps[step_id] = item
            self.job_steps[name][step_id] = item
            if result.returncode and not step.get('continue-on-error', False):
                self.job_ok = False
                self.ok = False
            if step_id == 'synthetic_catalog' and self.controls.get('cancel_after_catalog'):
                self.cancelled = True
                self.job_ok = False
                self.ok = False
        self.job_outcomes[name] = 'success' if self.job_ok else 'failure'

    def run(self):
        update = self.workflow['jobs']['update-dependencies']
        if self.expression(update.get('if', 'True')):
            self.run_job('update-dependencies', update)
            self.job_outputs['update-dependencies'] = {key: self.expand(value) for key, value in update.get('outputs', {}).items()}
        else:
            self.job_outcomes['update-dependencies'] = 'skipped'
        verify = self.workflow['jobs']['verify-main']
        if self.expression(verify.get('if', 'True')):
            self.run_job('verify-main', verify)
        else:
            self.job_outcomes['verify-main'] = 'skipped'
        return self

    @property
    def events(self):
        path = self.control / 'events.jsonl'
        return [json.loads(line) for line in path.read_text().splitlines()] if path.exists() else []

    def events_of(self, kind):
        return [e for e in self.events if e['kind'] == kind]

    def remote(self, path, ref='main'):
        return self.call('--git-dir', str(self.origin), 'show', f'{ref}:{path}')

    def close(self):
        self.temp.cleanup()


def exercise(workflow, publisher, verifier, reporter, name, assertion, **options):
    fixture = Fixture(workflow, publisher, verifier, reporter, **options)
    try:
        fixture.run()
        assert not fixture.events_of('secret-leak'), 'verification inherited a secret'
        assertion(fixture)
        assert fixture.call('-C', str(fixture.repo), 'worktree', 'list', '--porcelain').count('worktree ') == 1, 'candidate worktrees remain'
    except Exception:
        print(f'FAILED scenario {name}:\n{fixture.log}', file=sys.stderr)
        raise
    finally:
        fixture.close()
    print('update-workflow: ok - ' + name)


def require(condition, message):
    assert condition, message


def publish_precedes_verification(f):
    pushes = f.events_of('pushed')
    verifies = f.events_of('verify')
    require(pushes, 'nothing was published')
    require(verifies, 'published main was not verified')
    kinds = [event['kind'] for event in f.events]
    require(max(i for i, kind in enumerate(kinds) if kind == 'pushed') < min(i for i, kind in enumerate(kinds) if kind == 'verify'), 'verification ran before publication')
    main_sha = f.call('--git-dir', str(f.origin), 'rev-parse', 'main').strip()
    require(all(event['sha'] == main_sha for event in verifies), 'verification did not run on published main')
    require(f.steps['verify']['outcome'] == 'success', 'post-publication verification did not pass')
    require(f.job_outcomes.get('verify-main') == 'success', 'verify-main did not succeed')


def no_pr_operations(f):
    require(not [e for e in f.events_of('gh') if e['args'][:1] == ['pr']], 'workflow performed a PR operation')


def issue_body(f):
    path = f.control / 'issue-body.md'
    require(path.is_file(), 'verification failure did not report an issue')
    return path.read_text()


def bounded_verification(f):
    require(f.ok, 'bounded dependency verification exhausted runner disk')
    builds = [e for e in f.events_of('verify') if e['scope'] == 'dependencies' and e['command'] == 'build']
    targets = [a for e in builds for a in e['args'] if a.startswith('.#')]
    require(sorted(targets) == sorted(['.#checks.x86_64-linux.' + n for n in ('light', 'host-a', 'host-b')] + ['.#vmChecks.' + n for n in ('first', 'second')]), 'individual verification skipped or duplicated a check or VM test')
    publish_precedes_verification(f)


def behavioral_tests(workflow, publisher, verifier, reporter):
    def happy(f):
        require(f.ok, 'successful workflow failed')
        require(f.job_outcomes['update-dependencies'] == 'success', 'publication job failed')
        require('new' in f.remote('home/h82/agents/synthetic-catalog.json'), 'snapshot was not published')
        require('updated dependency' in f.remote('tracked.txt'), 'dependency was not published')
        publish_precedes_verification(f)
        no_pr_operations(f)
    exercise(workflow, publisher, verifier, reporter, 'all parts publish directly, then verify-main checks main', happy)

    for part, selected in [('catalogs', 'synthetic-fetch'), ('dependencies', 'dependency-update')]:
        def selection(f, selected=selected):
            require(f.ok, 'selected run failed')
            other = 'dependency-update' if selected == 'synthetic-fetch' else 'synthetic-fetch'
            require(bool(f.events_of(selected)), 'manual selection did not run its part')
            require(not f.events_of(other), 'manual selection ran another producer')
            publish_precedes_verification(f)
        exercise(workflow, publisher, verifier, reporter, 'manual ' + part, selection, part=part)
    exercise(workflow, publisher, verifier, reporter, 'scheduled all-parts run', happy, part='', event='schedule')
    exercise(workflow, publisher, verifier, reporter, 'all checks and VMs fit a bounded runner disk after publication', bounded_verification, part='dependencies', bounded_disk=True)

    def cancelled(f):
        require(not f.events_of('push-attempt'), 'cancelled run reached publication')
        require(f.steps['prepare_dependencies']['outcome'] == 'skipped', 'cancelled run started another producer')
        require(not f.events_of('verify'), 'cancelled run verified main')
        require('verify-main' not in f.jobs_run, 'cancelled run started verify-main')
    exercise(workflow, publisher, verifier, reporter, 'cancellation stops publication and verify-main', cancelled, cancel_after_catalog=True)

    def no_changes(f):
        require(f.ok, 'no-change workflow failed')
        require(not f.events_of('verify') and not f.events_of('push-attempt'), 'no-change run verified or pushed')
        require(f.job_outputs['update-dependencies']['published'] == 'false', 'no-change run reported publication')
        require('verify-main' not in f.jobs_run, 'no-change run started verify-main')
    exercise(workflow, publisher, verifier, reporter, 'no candidates skip publication and verify-main', no_changes, deps_change=False, catalog_change=False)

    def catalog_failure(f):
        require(not f.ok, 'catalog failure was hidden')
        require(f.job_outcomes['update-dependencies'] == 'failure', 'catalog failure did not fail the update job')
        require('old' in f.remote('home/h82/agents/synthetic-catalog.json'), 'failed catalog leaked')
        require('updated dependency' in f.remote('tracked.txt'), 'catalog failure blocked dependency publication')
        publish_precedes_verification(f)
    exercise(workflow, publisher, verifier, reporter, 'catalog fetch failure does not block dependencies or verification', catalog_failure, catalog_fetch_fail=True)

    def synthetic_published(f):
        require(f.ok, 'a successful Synthetic catalog refresh failed the workflow')
        require('new' in f.remote('home/h82/agents/synthetic-catalog.json'), 'Synthetic snapshot was not published')
        log = f.call('--git-dir', str(f.origin), 'log', '--format=%s', f'{f.base}..main').splitlines()
        require(log == ['chore(agents): refresh the synthetic catalog snapshot'], 'the Synthetic snapshot needs its own commit: ' + repr(log))
        require(f.events_of('synthetic-fetch'), 'Synthetic snapshot change was not fetched')
        publish_precedes_verification(f)
    exercise(workflow, publisher, verifier, reporter, 'a Synthetic snapshot change publishes before verification', synthetic_published, part='catalogs', deps_change=False)

    def verification_failure(f, target):
        require(not f.ok, 'post-publication verification failure was hidden')
        require(f.job_outcomes['update-dependencies'] == 'success', 'verification failure changed the publication outcome')
        require('updated dependency' in f.remote('tracked.txt'), 'verification failure removed the published dependency')
        require(f.steps['verify']['outcome'] == 'failure', 'verify-main did not fail')
        require(f.job_outcomes['verify-main'] == 'failure', 'verify-main failure was hidden')
        require(f.steps['report']['outcome'] == 'success', 'verification failure was not reported')
        body = issue_body(f)
        require('## Post-publication verification failed' in body, 'issue body lost its heading')
        require('https://github.com/example/dotfiles/actions/runs/1729' in body, 'issue body lost its run link')
        require(target in body, 'issue body omitted the failed check: ' + target)
        no_pr_operations(f)
    for target, marker in [('fmt', '`fmt`'), ('flake', '`check`'), ('build', '`checks.x86_64-linux-light`')]:
        exercise(workflow, publisher, verifier, reporter, 'post-publication verification failure: ' + target, lambda f, marker=marker: verification_failure(f, marker), verify_fail=target)

    def discovery_failure(f):
        require(not f.ok, 'target discovery failure was hidden')
        require(f.job_outcomes['update-dependencies'] == 'success', 'discovery failure changed the publication outcome')
        require('updated dependency' in f.remote('tracked.txt'), 'discovery failure removed the published dependency')
        marker = 'target discovery failed for ' + f.controls['eval_fail']
        require(marker in issue_body(f), 'target discovery error was omitted from the issue')
        require(marker in (f.root / 'summary').read_text(), 'target discovery error was omitted from the summary')
        require(any(e['command'] == 'build' for e in f.events_of('verify')), 'target discovery failure skipped the independent verification group')
        no_pr_operations(f)
    for group in ('checks.x86_64-linux', 'vmChecks'):
        exercise(workflow, publisher, verifier, reporter, 'target discovery failure is reported: ' + group, discovery_failure, part='dependencies', eval_fail=group)

    def bounded_body(f):
        require(f.steps['report']['outcome'] == 'success', 'large logs prevented issue reporting')
        body = issue_body(f)
        require(len(body) <= 65536 and 'https://github.com/example/dotfiles/actions/runs/1729' in body, 'issue body lost its bound or full-log link')
        require('Repair them in a follow-up change' in body, 'truncation removed repair instructions')
        require(f.job_outcomes['update-dependencies'] == 'success', 'large-log verification failure changed the publication outcome')
        require('updated dependency' in f.remote('tracked.txt'), 'large-log verification failure removed the published dependency')
        summary = f.root / 'summary'
        require(summary.stat().st_size < 1024 ** 2 and 'workflow run' in summary.read_text(), 'verbose failures overflowed the step summary or lost its run link')
        no_pr_operations(f)
    exercise(workflow, publisher, verifier, reporter, 'large failure logs stay bounded in the issue and summary', bounded_body, part='dependencies', verify_fail='build', large_logs=True, log_repeat=60000)

    def update_failure(f):
        require(not f.ok, 'updater failure was hidden')
        require(f.job_outcomes['update-dependencies'] == 'failure', 'updater failure did not fail the update job')
        require('new' in f.remote('home/h82/agents/synthetic-catalog.json'), 'failed updater blocked catalog')
        require('base dependency' in f.remote('tracked.txt'), 'partial updater output leaked')
        require(f.job_outcomes['verify-main'] == 'success', 'catalog publication did not verify main')
    exercise(workflow, publisher, verifier, reporter, 'partial failed updater state stays isolated', update_failure, deps_update_fail=True)

    def existing_issue(f):
        require((f.control / 'issue-edited').read_text() == '7', 'existing verification issue was not updated')
        require(not (f.control / 'issue-created').exists(), 'existing verification issue was duplicated')
        require('## Post-publication verification failed' in issue_body(f), 'existing issue lost the failure report')
        no_pr_operations(f)
    exercise(workflow, publisher, verifier, reporter, 'existing open verification issue is updated', existing_issue, verify_fail='fmt', existing_issue=True)

    def new_issue(f):
        require((f.control / 'issue-created').read_text() == 'chore(deps): main verification failed', 'new verification issue has the wrong title')
        require(not (f.control / 'issue-edited').exists(), 'new verification issue edited an unrelated issue')
        require('## Post-publication verification failed' in issue_body(f), 'new issue lost the failure report')
        no_pr_operations(f)
    exercise(workflow, publisher, verifier, reporter, 'unrelated open issues are ignored and a new issue is created', new_issue, verify_fail='fmt')

    def interrupted(f):
        require(not f.ok, 'interrupted verification was hidden')
        require(f.job_outcomes['update-dependencies'] == 'success', 'interrupted verification changed the publication outcome')
        require('updated dependency' in f.remote('tracked.txt'), 'interrupted verification removed the published dependency')
        body = issue_body(f)
        require('checks.x86_64-linux-host-b' in body, 'interrupted verification lost the current target')
        require('https://github.com/example/dotfiles/actions/runs/1729' in body, 'interrupted verification lost its run link')
        no_pr_operations(f)
    exercise(workflow, publisher, verifier, reporter, 'interrupted verification reports its current target', interrupted, part='dependencies', interrupt_verify=True)

    def lookup_failed(f):
        require(not f.ok, 'failed issue lookup was hidden')
        require(f.job_outcomes['update-dependencies'] == 'success', 'failed issue lookup changed the publication outcome')
        require('updated dependency' in f.remote('tracked.txt'), 'failed issue lookup removed the published dependency')
        require(f.steps['report']['outcome'] == 'failure', 'failed issue lookup did not fail the report step')
        require(not (f.control / 'issue-body.md').exists(), 'failed issue lookup wrote an issue')
        writes = [e for e in f.events_of('gh') if e['args'][:2] in (['issue', 'create'], ['issue', 'edit'])]
        require(not writes, 'failed issue lookup attempted an issue write')
        no_pr_operations(f)
    exercise(workflow, publisher, verifier, reporter, 'failed issue lookup is fail-closed', lookup_failed, verify_fail='fmt', issue_lookup_fail=True)

    def diverged(f):
        require(f.ok, 'diverged publication failed')
        require('concurrent' in f.remote('concurrent.txt'), 'concurrent main commit lost')
        require(len(f.events_of('push-attempt')) == 1, 'rebase did not avoid a push rejection')
        publish_precedes_verification(f)
    for part in ('catalogs', 'dependencies'):
        exercise(workflow, publisher, verifier, reporter, 'diverged main is rebased before publication: ' + part, diverged, part=part, move_fetch=2)

    def rejected(f):
        require(f.ok, 'one rejected push was not recovered')
        require(len(f.events_of('push-attempt')) == 2, 'publisher did not retry exactly once')
        publish_precedes_verification(f)
    exercise(workflow, publisher, verifier, reporter, 'rejected push rebases and retries once', rejected, part='catalogs', race_pushes=1)

    def twice(f):
        require(not f.ok, 'two rejected pushes succeeded')
        require(f.job_outcomes['update-dependencies'] == 'failure', 'rejected publication did not fail the update job')
        require(len(f.events_of('push-attempt')) == 2 and not f.events_of('pushed'), 'publisher exceeded retry bound or published rejected candidate')
        require('verify-main' not in f.jobs_run, 'rejected publication verified main')
        no_pr_operations(f)
    exercise(workflow, publisher, verifier, reporter, 'second rejected push fails without another retry', twice, part='catalogs', race_pushes=2)

    def lost_push_response(f):
        require(f.ok, 'accepted push with lost response failed the workflow')
        require(f.job_outputs['update-dependencies']['published'] == 'true', 'accepted push with lost response reported no publication')
        require('updated dependency' in f.remote('tracked.txt'), 'accepted push with lost response missed the dependency')
        require(f.job_outcomes['verify-main'] == 'success' and f.steps['verify']['outcome'] == 'success', 'accepted push with lost response did not verify main')
        no_pr_operations(f)
    exercise(workflow, publisher, verifier, reporter, 'accepted push with lost response still verifies main', lost_push_response, part='dependencies', lost_push_response=True)

    def retry_lost_push_response(f):
        require(f.ok, 'accepted retry push with lost response failed the workflow')
        require(f.job_outputs['update-dependencies']['published'] == 'true', 'accepted retry push with lost response reported no publication')
        require('updated dependency' in f.remote('tracked.txt'), 'accepted retry push with lost response missed the dependency')
        require('concurrent' in f.remote('concurrent.txt'), 'accepted retry push with lost response lost concurrent main')
        require(f.job_outcomes['verify-main'] == 'success' and f.steps['verify']['outcome'] == 'success', 'accepted retry push with lost response did not verify main')
        no_pr_operations(f)
    exercise(workflow, publisher, verifier, reporter, 'accepted retry push with lost response still verifies main', retry_lost_push_response, part='dependencies', race_pushes=1, lost_push_response=2)

    def setup_failure(f):
        require(not f.ok, 'verify-main setup failure was hidden')
        require(f.job_outcomes['update-dependencies'] == 'success', 'verify-main setup failure changed the publication outcome')
        require(f.steps['report']['outcome'] == 'success', 'verify-main setup failure was not reported')
        body = issue_body(f)
        require('No failed checks were recorded' in body, 'setup failure report lost its empty-checks note')
        require('https://github.com/example/dotfiles/actions/runs/1729' in body, 'setup failure report lost its run link')
        no_pr_operations(f)
    exercise(workflow, publisher, verifier, reporter, 'verify-main setup failure still reports an issue', setup_failure, part='dependencies', fail_verify_setup=True)

    def conflict(f):
        require(not f.ok, 'conflicted candidate was pushed')
        require(not f.events_of('push-attempt'), 'conflicted candidate reached push')
        require('verify-main' not in f.jobs_run, 'conflicted candidate verified main')
        require('other' in f.remote('home/h82/agents/synthetic-catalog.json') if f.part == 'catalogs' else 'concurrent dependency' in f.remote('tracked.txt'), 'concurrent main content was lost')
        no_pr_operations(f)
    exercise(workflow, publisher, verifier, reporter, 'catalog rebase conflict aborts and pushes nothing', conflict, part='catalogs', move_fetch=2, conflict=True)
    exercise(workflow, publisher, verifier, reporter, 'dependency rebase conflict aborts and pushes nothing', conflict, part='dependencies', move_fetch=2, dependency_conflict=True)

    def no_token(f):
        require(not f.ok, 'missing push token succeeded')
        require(not f.events_of('push-attempt') and 'GH_TOKEN_FOR_UPDATES' in f.log, 'missing token pushed or was not named')
        require(not f.events_of('verify') and not f.events_of('dependency-update') and not f.events_of('synthetic-fetch'), 'missing push token started expensive maintenance')
        require(not f.events_of('gh'), 'missing push token called GitHub')
    for part in ('catalogs', 'dependencies', 'all'):
        exercise(workflow, publisher, verifier, reporter, 'missing push token stops ' + part + ' before maintenance', no_token, part=part, missing_token=True)

    def feature(f):
        require(f.ok, 'feature dispatch failed')
        names = f.call('--git-dir', str(f.origin), 'ls-tree', '--name-only', 'main').splitlines()
        require('feature.txt' not in names, 'dispatch published feature commits')
    exercise(workflow, publisher, verifier, reporter, 'dispatch checks out main rather than feature commits', feature, part='catalogs', feature_dispatch=True)

    def same_snapshot(f):
        require(f.ok, 'converged snapshot failed')
        require(not f.events_of('push-attempt'), 'snapshot already on main was pushed again')
        require(f.job_outputs['update-dependencies']['published'] == 'false', 'already-applied snapshot reported publication')
        require('verify-main' not in f.jobs_run, 'already-applied snapshot verified main')
    exercise(workflow, publisher, verifier, reporter, 'snapshot changed on main during run needs no duplicate push', same_snapshot, part='catalogs', move_fetch=2, same_snapshot=True)


def mutation_tests(workflow, publisher, verifier, reporter):
    def caught(name, wf, pub, ver, rep, assertion, expected, **options):
        f = Fixture(wf, pub, ver, rep, **options)
        try:
            f.run()
            try:
                assertion(f)
            except AssertionError as error:
                require(expected in str(error), 'mutation failed for another reason: ' + str(error))
            else:
                raise AssertionError('guard mutation survived: ' + name)
        finally:
            f.close()
        print('update-workflow: mutation caught - ' + name)

    def no_push(f):
        require(not f.events_of('push-attempt'), 'failed publication reached push')

    def no_verify(f):
        require(not f.events_of('verify'), 'unchanged run performed verification')

    def no_duplicate_push(f):
        require(not f.events_of('push-attempt'), 'already-applied snapshot reached push')

    def selected_only(f):
        require(not f.events_of('synthetic-fetch'), 'manual dependencies ran catalogs')

    for name, before, after, expected in [
        ('aggregate flake build', 'check --no-build', 'check', 'bounded dependency verification exhausted runner disk'),
        ('GC threshold removed', 'min-free 8589934592', 'min-free 0', 'bounded dependency verification exhausted runner disk'),
        ('VM group skipped', '    build_targets vmChecks', '    :', 'individual verification skipped or duplicated'),
    ]:
        require(before in verifier, 'missing bounded verification mutation anchor: ' + name)
        caught(name, workflow, publisher, verifier.replace(before, after, 1), reporter, bounded_verification, expected, part='dependencies', bounded_disk=True)

    wf = copy.deepcopy(workflow)
    next(s for s in wf['jobs']['update-dependencies']['steps'] if s.get('id') == 'prepare_catalogs')['if'] = '!cancelled()'
    caught('manual selection guard removed', wf, publisher, verifier, reporter, selected_only, 'manual dependencies ran catalogs', part='dependencies')

    wf = copy.deepcopy(workflow)
    step = next(s for s in wf['jobs']['update-dependencies']['steps'] if s.get('id') == 'publish_catalogs')
    step['if'] = step['if'].replace('!cancelled()', 'always()')
    caught('cancellation guard removed', wf, publisher, verifier, reporter, no_push, 'failed publication reached push', cancel_after_catalog=True)

    wf = copy.deepcopy(workflow)
    step = next(s for s in wf['jobs']['update-dependencies']['steps'] if s.get('id') == 'prepare_dependencies')
    anchor = 'git worktree add --detach "$RUNNER_TEMP/updates/dependencies" origin/main'
    require(anchor in step['run'], 'missing candidate isolation mutation anchor')
    step['run'] = step['run'].replace(anchor, 'git worktree add --detach "$RUNNER_TEMP/updates/dependencies" "$(git -C "$RUNNER_TEMP/updates/catalogs" rev-parse HEAD)"')

    def isolated(f):
        require('old' in f.remote('home/h82/agents/synthetic-catalog.json'), 'failed catalog candidate leaked into dependency publication')
        require('updated dependency' in f.remote('tracked.txt'), 'dependency publication did not succeed')
    caught('dependency candidate isolation removed', wf, publisher, verifier, reporter, isolated, 'failed catalog candidate leaked', part='all', race_pushes=2)

    wf = copy.deepcopy(workflow)
    wf['jobs']['update-dependencies']['timeout-minutes'] = 90
    try:
        policy(wf)
    except AssertionError as error:
        require('cleanup budget' in str(error), 'timeout mutation failed for another reason: ' + str(error))
    else:
        raise AssertionError('job timeout mutation survived')
    print('update-workflow: mutation caught - job timeout truncates sequential step budget')

    wf = copy.deepcopy(workflow)
    wf['jobs']['verify-main']['if'] = wf['jobs']['verify-main']['if'].replace(" && needs.update-dependencies.outputs.published == 'true'", '')
    caught('verify-main publication guard removed', wf, publisher, verifier, reporter, no_verify, 'unchanged run performed verification', deps_change=False, catalog_change=False)

    wf = copy.deepcopy(workflow)
    next(s for s in wf['jobs']['verify-main']['steps'] if s.get('id') == 'report')['if'] = "failure() && steps.verify.outcome == 'success'"

    def reported(f):
        issue_body(f)
    caught('verification report step disabled', wf, publisher, verifier, reporter, reported, 'verification failure did not report an issue', verify_fail='fmt')

    start = publisher.index('if [ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ]; then')
    end = publisher.index('\nfi', start) + len('\nfi')
    caught('already-applied snapshot guard removed', workflow, publisher[:start] + publisher[end:], verifier, reporter, no_duplicate_push, 'already-applied snapshot reached push', part='catalogs', move_fetch=2, same_snapshot=True)

    wf = copy.deepcopy(workflow)
    wf['jobs']['update-dependencies'].setdefault('env', {})['UPDATE_ROOT'] = '${{ runner.temp }}/updates'
    with tempfile.TemporaryDirectory(prefix='update-workflow-validation-') as directory:
        path = Path(directory, 'invalid.yml')
        path.write_text(json.dumps(wf))
        result = subprocess.run(['actionlint', '-shellcheck=', '-pyflakes=', str(path)], text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        require(result.returncode != 0 and 'context "runner" is not allowed here' in result.stdout, 'invalid job context survived workflow validation: ' + result.stdout)
    print('update-workflow: mutation caught - runner context in job environment')


if __name__ == '__main__':
    wf = workflow_json(sys.argv[1])
    policy(wf)
    print('update-workflow: policy passed')
    if len(sys.argv) == 5:
        pub, ver, rep = (Path(arg).read_text() for arg in sys.argv[2:5])
        known = json.loads(os.environ.get('UPDATE_CHECK_NAMES', '[]'))
        if known:
            targets = [word for word in shlex.split(ver) if word.startswith('.#checks.x86_64-linux.')]
            assert targets and all(target.removeprefix('.#checks.x86_64-linux.') in known for target in targets), 'catalog verifier refers to a removed check'
        behavioral_tests(wf, pub, ver, rep)
        mutation_tests(wf, pub, ver, rep)
    elif len(sys.argv) != 2:
        raise SystemExit('usage: update-workflow.py WORKFLOW [PUBLISHER VERIFIER REPORTER]')