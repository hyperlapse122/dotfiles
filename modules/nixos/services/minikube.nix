{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.my.minikube;

  # minikube reads these instead of flags or `minikube config`, so the unit
  # and a hand-run `minikube start` choose the same Docker cluster.
  # MINIKUBE_PROFILE pins the cluster over the profile `minikube profile`
  # persists, so a switch mid-session cannot redirect the unit's stop.
  minikubeEnvironment = {
    MINIKUBE_PROFILE = "minikube";
    MINIKUBE_DRIVER = "docker";
    MINIKUBE_CONTAINER_RUNTIME = "containerd";
  };
in
{
  options.my.minikube = {
    enable = lib.mkEnableOption "a minikube cluster on the Docker Engine, started with the user's session";
  };

  config = lib.mkIf cfg.enable {
    environment.sessionVariables = minikubeEnvironment;

    # Type=exec is active once minikube runs, so a first start that pulls
    # images for minutes does not hold the graphical session startup.
    # RemainAfterExit keeps the unit active after a successful start, so
    # ExecStop stops the node at session end and its state stays on disk.
    # Only the configured account is in the docker group, so the cluster
    # starts only in that account's manager.
    systemd.user.services.minikube = {
      description = "minikube cluster";
      wantedBy = [ "graphical-session.target" ];
      partOf = [ "graphical-session.target" ];
      unitConfig.ConditionUser = config.my.user.name;
      path = [ config.virtualisation.docker.package ];
      environment = minikubeEnvironment;
      serviceConfig = {
        Type = "exec";
        RemainAfterExit = true;
        ExecStart = "${lib.getExe pkgs.minikube} start";
        ExecStop = "${lib.getExe pkgs.minikube} stop";
      };
    };
  };
}
