# The container registries the credential helper answers for, with the
# account and the token file under `dir` each one uses. `users` carries the
# account names (github, gitlab, jpi, docker). The NixOS secrets module passes
# /run/secrets/cli-auth; a non-NixOS host passes its user-owned state
# directory.
{ dir, users }:
let
  dockerHub = {
    username = users.docker;
    secret = "${dir}/docker_token";
  };
in
{
  "ghcr.io" = {
    username = users.github;
    secret = "${dir}/github_container_token";
  };
  "registry.gitlab.com" = {
    username = users.gitlab;
    secret = "${dir}/gitlab_container_token";
  };
  "registry.jpi.app" = {
    username = users.jpi;
    secret = "${dir}/jpi_container_token";
  };
  # The Docker CLI asks for Docker Hub by its index URL, other tools by name.
  "docker.io" = dockerHub;
  "https://index.docker.io/v1/" = dockerHub;
}
