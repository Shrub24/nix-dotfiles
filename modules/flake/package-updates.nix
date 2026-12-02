{ inputs, ... }:
{
  ci.updates.packages = {
    pi-plugins = { };
    xberg-cli = { };
  };

  perSystem =
    { pkgs, system, ... }:
    let
      repoPkgs = pkgs.extend (import ../../pkgs { inherit inputs system; });
    in
    {
      packages = {
        inherit (repoPkgs) pi-plugins xberg-cli;
        # Regenerate the plugin lock from the pins already in the tree: the step to
        # run after a pi-extensions bump. A pin move regenerates it within the
        # package updater's own run.
        update-plugin-lock = repoPkgs.pi-plugins.passthru.updateLock;
      };
    };
}
