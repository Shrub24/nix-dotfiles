{
  config,
  inputs,
  lib,
  ...
}:
let
  primaryUser = {
    name = "saurabhj";
    uid = 1000;
    gid = 1000;
  };
  system = "x86_64-linux";
  hostId = "spectre";
  currentHost = {
    id = hostId;
    inherit primaryUser;
    peers = lib.removeAttrs config.topology.hosts [ hostId ];
  };
  currentHostModule = { inherit currentHost; };
  dispatch = inputs.nix-fleet.lib.buildProfile;
  sshOptions = {
    ControlMaster = "auto";
  };
  sshTrust = dispatch.resolveHosts config.fleet {
    legion = { inherit sshOptions; };
    home-forge = { inherit sshOptions; };
    la-admin-1 = { inherit sshOptions; };
    oci-melb-1 = { inherit sshOptions; };
  };
  sshTrustModule = { inherit sshTrust; };
  overlay = import ../../pkgs { inherit inputs system; };
  insecurePackages = [ "firefox-esr-140-bin-unwrapped-140.17.0esr" ];
  unfreePredicate =
    pkg:
    builtins.elem (lib.getName pkg) [
      "unrar"
      "bws"
    ]
    || lib.hasPrefix "firefox-esr-" (lib.getName pkg);
  pkgsUnfree = import inputs.nixpkgs {
    inherit system;
    overlays = [ overlay ];
    config = {
      allowUnfree = true;
      permittedInsecurePackages = insecurePackages;
    };
  };
  hmAspect = name: config.flake.modules.homeManager.${name};
  nixosAspect = name: config.flake.modules.nixos.${name};

  hmAspects = [
    "current-host"
    "pi"
    "pi-otel"
    "magic-context"
    "mcp-nixos"
    "herdr"
    "radar"
    "dev-tools"
    "lsp"
    "nvim"
    "cli"
    "previews"
    "fzf-tools"
    "yazi"
    "vifm"
    "vcs"
    "languages"
    "intelli-shell"
    "lazyjournal"
    "mise"
    "direnv"
    "niri"
    "nix"
    "noctalia"
    "vicinae"
    "portals"
    "fonts"
    "libinput"
    "audio"
    "pavucontrol"
    "kde-apps"
    "gtk"
    "libreoffice"
    "util-apps"
    "defaults"
    "shell"
    "zoxide"
    "fish"
    "starship"
    "tmux"
    "wezterm"
    "kitty"
    "foot"
    "ssh"
    "mosh"
    "tailscale"
    "sops-foundation"
    "credentials"
    "firefox"
    "thunderbird"
    "zathura"
    "fractal"
    "nixbot"
  ];

  nixosAspects = [
    "current-host"
    "foundation"
    "fish"
    "network"
    "boot"
    "ssh"
    "sops-systemd-activation"
    "tailscale"
    "greeter"
    "niri"
    "nix"
    "notify"
    "telemetry"
    "node-exporter"
    "beszel-agent"
    "audio"
    "bluetooth"
    "power"
    "containers"
    "desktop-services"
    "kde-apps"
    "gtk"
    "wireshark"
    "mosh"
  ];

  nixosConfiguration = inputs.nixpkgs.lib.nixosSystem {
    modules = [
      currentHostModule
      sshTrustModule
      (import ./spectre/_nixos.nix { inherit primaryUser; })
      inputs.disko.nixosModules.disko
      (import ./spectre/_disko.nix { })
      { nixpkgs.overlays = [ overlay ]; }
      {
        nixpkgs.config = {
          allowUnfreePredicate = unfreePredicate;
          permittedInsecurePackages = insecurePackages;
        };
      }
      inputs.home-manager.nixosModules.home-manager
      {
        # Home Manager via useUserPackages + xdg.portal needs this (home-manager assertion).
        environment.pathsToLink = [
          "/share/applications"
          "/share/xdg-desktop-portal"
        ];
      }
      {
        home-manager = {
          useGlobalPkgs = true;
          useUserPackages = true;
          # Without this, a pre-existing unmanaged file at an HM target aborts
          # the first activation instead of being moved aside.
          backupFileExtension = "backup";
          users.${primaryUser.name} = {
            imports = [
              currentHostModule
              sshTrustModule
              (import ./spectre/_home.nix { inherit primaryUser; })
            ]
            ++ map hmAspect hmAspects;
          };
        };
      }
      # The embedded Home Manager's activation unit; host evals only.
      { services.notify.events."home-manager-${primaryUser.name}".failure.severity = "critical"; }
    ]
    ++ map nixosAspect nixosAspects;
  };
in
{
  config = {
    topology.hosts.${hostId} = {
      inherit primaryUser;
      sshUser = primaryUser.name;
    };

    flake.nixosConfigurations.${hostId} = nixosConfiguration;

    flake.checks.${system}.nixos-spectre = nixosConfiguration.config.system.build.toplevel;

    perSystem = _: {
      # Manual VM gate: out of `checks`, whose cache-root the merge builds and
      # pins. Headless — the point is that it boots.
      legacyPackages.vm-tests-spectre.vm-spectre-boot = pkgsUnfree.testers.runNixOSTest {
        name = "vm-spectre-boot";
        nodes.spectre = {
          imports = map nixosAspect nixosAspects ++ [
            currentHostModule
            sshTrustModule
            inputs.home-manager.nixosModules.home-manager
          ];
          # No age key inside the VM: keep the registration, drop the secret.
          services.notify.secretFiles.hostSystem = lib.mkForce null;
          fileSystems."/" = {
            device = "/dev/vda";
            fsType = "ext4";
            autoFormat = true;
          };
          boot.loader.grub.device = "/dev/vda";
          boot.initrd.availableKernelModules = [ "virtio_blk" ];
          boot.initrd.kernelModules = [ "virtio_blk" ];
          virtualisation.graphics = false;
          services.btrfs.autoScrub.enable = lib.mkForce false;
          system.stateVersion = "26.11";
          networking.hostName = "spectre";
          users.users.${primaryUser.name}.initialPassword = "nixos";
          environment.pathsToLink = [
            "/share/applications"
            "/share/xdg-desktop-portal"
          ];
          home-manager = {
            useGlobalPkgs = true;
            useUserPackages = true;
            users.${primaryUser.name} = {
              imports = [
                currentHostModule
                sshTrustModule
                (import ./spectre/_home.nix { inherit primaryUser; })
              ]
              ++ map hmAspect (
                lib.subtractLists [
                  "sops-foundation"
                  "credentials"
                  "nix"
                ] hmAspects
              );
              home.username = primaryUser.name;
              home.homeDirectory = "/home/${primaryUser.name}";
              home.stateVersion = "26.11";
            };
          };
        };
        testScript = ''
          spectre.start()
          spectre.wait_for_unit("multi-user.target")
          spectre.succeed("nix-store --version")
          spectre.succeed("nix --store daemon store ping")
          spectre.wait_for_unit("nix-daemon.service")
          spectre.wait_for_unit("tailscaled.service")
          spectre.wait_for_unit("systemd-resolved.service")
          spectre.wait_for_unit("NetworkManager.service")
          spectre.wait_for_unit("sshd.service")
          spectre.wait_for_unit("home-manager-${primaryUser.name}.service")
        '';
      };
    };
  };
}
