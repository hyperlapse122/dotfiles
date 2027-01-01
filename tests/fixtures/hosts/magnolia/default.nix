# The macOS fixture: a non-default account under /Users, as on a work Mac, the
# TLS inspection CA trait with a fake CA, and the network recovery trait.
# Its one Dock host app lets a check see where host apps land in the order.
{
  my.user.name = "tester";
  my.user.home = "/Users/tester";
  my.sccache.enable = true;
  my.tlsInspectionCa.enable = true;
  my.networkRecovery.enable = true;
  my.dock.hostApps = [ "/Applications/Fixture Work.app" ];
}
