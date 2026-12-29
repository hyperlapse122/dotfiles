{ pkgs, inputs }:
let
  fixtures =
    pkgs.runCommand "fake-auth-secrets"
      {
        nativeBuildInputs = [
          pkgs.age
          pkgs.sops
        ];
      }
      ''
        mkdir -p $out
        age-keygen -o $out/key.txt
        recipient=$(age-keygen -y $out/key.txt)
        # tokscale_token and the agent API keys carry a space, which
        # publish-cli-auth rejects if it ever starts reading them while
        # publishing gh, glab, and npm credentials.
        printf 'github_token: FAKE_github\ngitlab_token: FAKE_gitlab\njpi_token: FAKE_jpi\ngithub_package_token: FAKE_github_package\ngitlab_package_token: FAKE_gitlab_package\njpi_package_token: FAKE_jpi_package\ngithub_container_token: FAKE_github_container\ngitlab_container_token: FAKE_gitlab_container\njpi_container_token: FAKE_jpi_container\n' > git.yaml
        printf 'tokscale_token: FAKE tokscale\nexa_api_key: FAKE exa\ncontext7_api_key: FAKE context7\nfigma_mcp_client_secret: FAKE figma\nsynthetic_api_key: FAKE synthetic\nopenrouter_api_key: FAKE openrouter\nopencode_go_api_key: FAKE opencode go\n' > services.yaml
        sops --encrypt --age "$recipient" --input-type yaml --output-type yaml git.yaml > $out/git-hosting.yaml
        sops --encrypt --age "$recipient" --input-type yaml --output-type yaml services.yaml > $out/provider-services.yaml
        sed 's/^opencode_go_api_key:.*/opencode_go_api_key: FAKE rotated opencode go/' services.yaml > rotated.yaml
        sops --encrypt --age "$recipient" --input-type yaml --output-type yaml rotated.yaml > $out/rotated.yaml
      '';
in
pkgs.testers.nixosTest {
  name = "auth-provisioning";
  nodes.missing = { ... }: {
    imports = [
      inputs.sops-nix.nixosModules.sops
      ../modules/shared/host.nix
      ../modules/nixos/system/secrets.nix
    ];
    system.switch.enable = true;
    boot.loader.grub.enable = pkgs.lib.mkForce false;
    my.user = {
      name = "alice";
      home = "/srv/workspace";
    };
    users.users.alice = {
      isNormalUser = true;
      home = "/srv/workspace";
    };
    my.cliAuth = {
      enable = true;
      sopsFiles.git-hosting = null;
    };
  };
  nodes.machine = { lib, ... }: {
    imports = [
      inputs.sops-nix.nixosModules.sops
      ../modules/shared/host.nix
      ../modules/nixos/system/secrets.nix
    ];
    system.switch.enable = true;
    boot.loader.grub.enable = pkgs.lib.mkForce false;
    my.user = {
      name = "alice";
      home = "/srv/workspace";
    };
    users.users.alice = {
      home = "/srv/workspace";
      isNormalUser = true;
      uid = 1000;
    };
    my.cliAuth = {
      enable = true;
      sopsFiles = {
        git-hosting = "${fixtures}/git-hosting.yaml";
        provider-services = "${fixtures}/provider-services.yaml";
      };
      enableTokscaleToken = true;
      enableExaApiKey = true;
      enableContext7ApiKey = true;
      enableFigmaMcpClientSecret = true;
      enableSyntheticApiKey = true;
      enableOpenRouterApiKey = true;
      enableOpencodeGoApiKey = true;
    };
    specialisation.rotated.configuration.my.cliAuth.sopsFiles.provider-services =
      lib.mkForce "${fixtures}/rotated.yaml";
    # Deliberately public fake key. Production never embeds a real key in the store.
    system.activationScripts.fixture = ''
      install -d -m 0700 /var/lib/sops-nix
      if [ ! -e /var/lib/sops-nix/fixture-initialized ]; then
        install -m 0600 ${fixtures}/key.txt /var/lib/sops-nix/key.txt
        touch /var/lib/sops-nix/fixture-initialized
      fi
    '';
    environment.systemPackages = [
      (import ../packages/gpg-tools.nix { inherit pkgs; }).restoreAgeIdentity
      pkgs.age
      pkgs.python3
      pkgs.gh
      pkgs.git
      pkgs.glab
    ];
    virtualisation.memorySize = 1536;
  };
  testScript = ''
    import json
    missing.start()
    missing.wait_for_unit("multi-user.target")
    missing.succeed("test -x /run/current-system/bin/switch-to-configuration")
    missing.fail("/run/current-system/bin/switch-to-configuration switch")
    missing.succeed("journalctl -u sops-install-secrets --no-pager | grep -q 'prepare secrets/git-hosting.yaml'")
    missing.fail("test -e /srv/workspace/.config/gh/hosts.yml")
    machine.start()
    machine.wait_for_unit("multi-user.target")
    unit = machine.succeed("systemctl show sops-install-secrets.service -p RequiresMountsFor --value")
    assert "/srv/workspace" in unit.split(), unit
    assert "/var/lib/sops-nix/key.txt" in unit.split(), unit
    gh = "/srv/workspace/.config/gh/hosts.yml"
    glab = "/srv/workspace/.config/glab-cli/config.yml"
    npmrc = "/srv/workspace/.npmrc"
    switch = "/run/current-system/bin/switch-to-configuration switch"
    def verify():
        machine.succeed("runuser -u alice -- test -x /run/secrets -a -x /run/secrets/cli-auth")
        config = json.loads(machine.succeed("cat " + gh))
        assert config["github.com"]["oauth_token"] == "FAKE_github"
        hosts = json.loads(machine.succeed("cat " + glab))["hosts"]
        assert hosts["gitlab.com"]["token"] == "FAKE_gitlab"
        assert hosts["git.jpi.app"]["token"] == "FAKE_jpi"
        machine.succeed("test $(stat -c '%a:%U' " + gh + ") = 600:alice")
        machine.succeed("test ! -L " + gh)
        machine.succeed("test $(stat -c '%a:%U' " + glab + ") = 600:alice")
        assert machine.succeed("cat " + npmrc).splitlines() == [
            "//npm.pkg.github.com/:_authToken=FAKE_github_package",
            "//gitlab.com/api/v4/:_authToken=FAKE_gitlab_package",
            "//git.jpi.app/api/v4/:_authToken=FAKE_jpi_package",
        ]
        machine.succeed("test $(stat -c '%a:%U' " + npmrc + ") = 600:alice")
        machine.succeed("runuser -u alice -- test -w " + gh + " -a -w " + glab)
        tokscale = "/run/secrets/cli-auth/tokscale_token"
        machine.succeed("runuser -u alice -- cat " + tokscale + " | grep -qx 'FAKE tokscale'")
        machine.succeed("test $(stat -L -c '%a:%U' " + tokscale + ") = 400:alice")
        exa = "/run/secrets/cli-auth/exa_api_key"
        machine.succeed("runuser -u alice -- cat " + exa + " | grep -qx 'FAKE exa'")
        machine.succeed("test $(stat -L -c '%a:%U' " + exa + ") = 400:alice")
        context7 = "/run/secrets/cli-auth/context7_api_key"
        machine.succeed("runuser -u alice -- cat " + context7 + " | grep -qx 'FAKE context7'")
        machine.succeed("test $(stat -L -c '%a:%U' " + context7 + ") = 400:alice")
        figma = "/run/secrets/cli-auth/figma_mcp_client_secret"
        machine.succeed("runuser -u alice -- cat " + figma + " | grep -qx 'FAKE figma'")
        machine.succeed("test $(stat -L -c '%a:%U' " + figma + ") = 400:alice")
        synthetic = "/run/secrets/cli-auth/synthetic_api_key"
        machine.succeed("runuser -u alice -- cat " + synthetic + " | grep -qx 'FAKE synthetic'")
        machine.succeed("test $(stat -L -c '%a:%U' " + synthetic + ") = 400:alice")
        openrouter = "/run/secrets/cli-auth/openrouter_api_key"
        machine.succeed("runuser -u alice -- cat " + openrouter + " | grep -qx 'FAKE openrouter'")
        machine.succeed("test $(stat -L -c '%a:%U' " + openrouter + ") = 400:alice")
        opencode_go = "/run/secrets/cli-auth/opencode_go_api_key"
        machine.succeed("runuser -u alice -- cat " + opencode_go + " | grep -qx 'FAKE opencode go'")
        machine.succeed("test $(stat -L -c '%a:%U' " + opencode_go + ") = 400:alice")
    verify()
    machine.succeed(switch)
    verify()
    machine.succeed("rm " + gh)
    machine.succeed(switch)
    verify()
    machine.succeed("mv /var/lib/sops-nix/key.txt /var/lib/sops-nix/key.backup")
    machine.fail(switch)
    machine.succeed("restore-age-identity --recipient $(age-keygen -y /var/lib/sops-nix/key.backup) < /var/lib/sops-nix/key.backup")
    machine.succeed("test $(stat -c '%a:%U:%G' /var/lib/sops-nix/key.txt) = 600:root:root")
    machine.succeed(switch)
    verify()
    machine.succeed("printf invalid > /var/lib/sops-nix/key.txt")
    machine.fail(switch)
    machine.succeed("restore-age-identity --recipient $(age-keygen -y /var/lib/sops-nix/key.backup) < /var/lib/sops-nix/key.backup")
    machine.succeed("test $(stat -c '%a:%U:%G' /var/lib/sops-nix/key.txt) = 600:root:root")
    machine.succeed(switch)
    verify()
    machine.succeed("rm -r /srv/workspace/.config/gh")
    machine.succeed("mkdir /root/protected; ln -s /root/protected /srv/workspace/.config/gh")
    machine.fail(switch)
    machine.succeed("test -z \"$(ls -A /root/protected)\"")
    machine.succeed("rm /srv/workspace/.config/gh")
    machine.succeed(switch)
    verify()
    machine.succeed("runuser -u alice -- env HOME=/srv/workspace gh auth token --hostname github.com | grep -qx FAKE_github")
    machine.succeed("runuser -u alice -- env HOME=/srv/workspace glab config get token --host gitlab.com | grep -qx FAKE_gitlab")
    machine.succeed("runuser -u alice -- env HOME=/srv/workspace glab config get token --host git.jpi.app | grep -qx FAKE_jpi")
    journal_output = machine.succeed("journalctl -u sops-install-secrets --no-pager")
    assert "FAKE_github" not in journal_output and "FAKE_gitlab" not in journal_output and "FAKE_jpi" not in journal_output
    assert "FAKE tokscale" not in journal_output
    assert "FAKE pi" not in journal_output
    assert "FAKE exa" not in journal_output
    assert "FAKE figma" not in journal_output
    assert "FAKE synthetic" not in journal_output
    assert "FAKE openrouter" not in journal_output
    assert "FAKE opencode go" not in journal_output
    def assert_published_key(expected):
        key = "/run/secrets/cli-auth/opencode_go_api_key"
        got = machine.succeed("runuser -u alice -- cat " + key).strip()
        assert got == expected, "SOPS publication did not publish the expected fixture"

    assert_published_key("FAKE opencode go")
    # A failed switch still repoints /run/current-system at the specialisation,
    # which holds no nested one, so resolve it before the first attempt.
    rotated = machine.succeed("readlink -f /run/current-system/specialisation/rotated").strip()
    rotate = rotated + "/bin/switch-to-configuration switch"
    machine.succeed("mv /var/lib/sops-nix/key.txt /var/lib/sops-nix/key.backup")
    machine.fail(rotate)
    assert_published_key("FAKE opencode go")
    machine.succeed("install -m 0600 /var/lib/sops-nix/key.backup /var/lib/sops-nix/key.txt")
    machine.succeed(rotate)
    assert_published_key("FAKE rotated opencode go")
  '';
}
