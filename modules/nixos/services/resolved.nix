{ config, lib, ... }:
{
  # resolved keeps an NXDOMAIN for the zone's SOA minimum TTL (1800 s on
  # Cloudflare), so a name looked up before its record existed stays
  # unresolvable for that long. Positive answers are still cached. Keyed on
  # resolved itself so any module that enables it gets the same policy.
  config = lib.mkIf config.services.resolved.enable {
    services.resolved.settings.Resolve = {
      Cache = "no-negative";
      # resolved answers and sends LLMNR by default, which these hosts never
      # did under resolvconf; keep single-label lookups off untrusted networks.
      LLMNR = "false";
      # Avahi answers and resolves mDNS when it runs; a second responder in
      # resolved on port 5353 competes with it for the same names.
      MulticastDNS = lib.mkIf config.services.avahi.enable "false";
    };
  };
}
