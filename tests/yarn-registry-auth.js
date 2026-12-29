// Runs the real Yarn against a local TLS proxy that answers for every host and
// records the authorization header each request carried.
const assert = require("node:assert/strict");
const { execFile } = require("node:child_process");
const fs = require("node:fs");
const http = require("node:http");
const https = require("node:https");
const path = require("node:path");

const { YARN, CERT, KEY, PLUGIN, PLUGIN_NO_TOKENS, PLUGIN_BAD_TOKENS } = process.env;
const TMP = process.env.TMPDIR;
let seen = [];

const upstream = https.createServer(
  { cert: fs.readFileSync(CERT), key: fs.readFileSync(KEY) },
  (request, response) => {
    seen.push([request.headers.host, request.headers.authorization]);
    response.setHeader("content-type", "application/json");
    response.end(
      JSON.stringify({
        name: "@team/pkg",
        "dist-tags": { latest: "1.0.0" },
        versions: { "1.0.0": { name: "@team/pkg", version: "1.0.0" } },
      }),
    );
  },
);
const proxy = http.createServer().on("connect", (request, socket) => {
  socket.on("error", () => {});
  socket.write("HTTP/1.1 200 OK\r\n\r\n");
  upstream.emit("connection", socket);
});

let count = 0;
async function authorization(registry, { plugin = PLUGIN, projectToken } = {}) {
  const root = path.join(TMP, `case-${count++}`);
  const project = path.join(root, "home/project");
  fs.mkdirSync(project, { recursive: true });
  fs.writeFileSync(
    path.join(root, "home/.yarnrc.yml"),
    JSON.stringify({ plugins: [{ path: plugin, spec: "plugin-registry-auth" }] }),
  );
  fs.writeFileSync(path.join(project, "package.json"), '{"name":"project"}');
  fs.writeFileSync(path.join(project, "yarn.lock"), "");
  fs.writeFileSync(
    path.join(project, ".yarnrc.yml"),
    JSON.stringify({
      enableTelemetry: false,
      enableStrictSsl: false,
      httpsProxy: `http://127.0.0.1:${proxy.address().port}`,
      npmScopes: {
        team: {
          npmRegistryServer: registry,
          ...(projectToken && { npmAuthToken: projectToken, npmAlwaysAuth: true }),
        },
      },
    }),
  );
  seen = [];
  await new Promise((resolve, reject) =>
    execFile(
      YARN,
      ["npm", "info", "@team/pkg", "--json"],
      { cwd: project, env: { ...process.env, HOME: path.join(root, "home") }, timeout: 60000 },
      (error, stdout, stderr) => (error ? reject(new Error(`${stdout}${stderr}`)) : resolve()),
    ),
  );
  assert.equal(seen.length, 1);
  assert.equal(seen[0][0], new URL(registry).host);
  return seen[0][1];
}

async function main() {
  await new Promise((resolve) => proxy.listen(0, "127.0.0.1", resolve));
  const gitlabProject = "https://gitlab.com/api/v4/projects/7/packages/npm";
  const cases = [
    ["https://npm.pkg.github.com", {}, "Bearer FAKE-github-package"],
    [gitlabProject, {}, "Bearer FAKE-gitlab-package"],
    ["https://git.jpi.app/api/v4/groups/3/-/packages/npm", {}, "Bearer FAKE-jpi-package"],
    ["https://gitlab.com/team/pages", {}, undefined],
    ["https://registry.example.com/api/v4", {}, undefined],
    [gitlabProject, { projectToken: "FAKE-project" }, "Bearer FAKE-project"],
    [gitlabProject, { plugin: PLUGIN_NO_TOKENS }, undefined],
    [gitlabProject, { plugin: PLUGIN_BAD_TOKENS }, undefined],
    ["https://npm.pkg.github.com", { plugin: PLUGIN_BAD_TOKENS }, undefined],
  ];
  for (const [registry, options, expected] of cases) {
    assert.equal(await authorization(registry, options), expected, `${registry} ${JSON.stringify(options)}`);
  }

  // Yarn itself never sends these two shapes.
  const { wrapNetworkRequest } = require(PLUGIN).factory().hooks;
  for (const extra of [
    { target: "http://npm.pkg.github.com/pkg" },
    { target: "https://npm.pkg.github.com/pkg", headers: { Authorization: "Bearer FAKE-project" } },
  ]) {
    const before = structuredClone(extra);
    const executor = async () => "response";
    assert.equal(await (await wrapNetworkRequest(executor, extra))(), "response");
    assert.deepEqual(extra, before);
  }
}

main().then(
  () => process.exit(0),
  (error) => {
    console.error(error);
    process.exit(1);
  },
);
