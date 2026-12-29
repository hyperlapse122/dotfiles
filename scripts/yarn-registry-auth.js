// Yarn plugin that signs npm registry requests with the published package tokens.
const { readFileSync } = require("fs");

const REGISTRIES = require("@REGISTRIES@");

function readToken(file) {
  try {
    const token = readFileSync(file, "utf8").trim();
    return /^[A-Za-z0-9._~+/=-]{1,8192}$/.test(token) ? token : null;
  } catch {
    return null;
  }
}

async function wrapNetworkRequest(executor, extra) {
  const url = new URL(extra.target);
  const registry = Object.hasOwn(REGISTRIES, url.host) ? REGISTRIES[url.host] : null;
  const headers = extra.headers ?? {};
  if (
    url.protocol === "https:" &&
    registry &&
    url.pathname.startsWith(registry.path) &&
    !Object.keys(headers).some((name) => name.toLowerCase() === "authorization")
  ) {
    const token = readToken(registry.secret);
    if (token) extra.headers = { ...headers, authorization: `Bearer ${token}` };
  }
  return executor;
}

module.exports = {
  name: "plugin-registry-auth",
  factory: () => ({ hooks: { wrapNetworkRequest } }),
};
