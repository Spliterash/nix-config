{
  description = "NixOS from Scratch";

  inputs = {
    nixpkgs.url = "nixpkgs/nixos-unstable";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    plasma-manager = {
      url = "github:nix-community/plasma-manager";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };
    nix-jetbrains-plugins = {
      url = "github:nix-community/nix-jetbrains-plugins";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    donutbrowser = {
      url = "github:donutbrowser/donutbrowser";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    impermanence = {
      url = "github:nix-community/impermanence";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };
    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    bootvine = {
      url = "git+https://codeberg.org/wvhulle/bootvine";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    llm-agents.url = "github:numtide/llm-agents.nix";
    microvm = {
      url = "github:microvm-nix/microvm.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-bwrapper = {
      url = "github:Naxdy/nix-bwrapper/v1.5.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-obtainium = {
      url = "github:Spliterash/nix-obtainium";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    photocraft = {
      url = "file+https://nix-obtainium.invalid/github/storytold/photocraft?asset=photocraft-*-linux-x86_64.deb";
      flake = false;
    };
    freesmlauncher = {
      url = "file+https://nix-obtainium.invalid/github/FreesmTeam/FreesmLauncher?asset=FreesmLauncher-Linux-Qt6-Portable-*.tar.gz";
      flake = false;
    };
    nixcord = {
      url = "github:4evy/nixcord";
      flake = false;
    };
    sunbird = {
      url = "file+https://nix-obtainium.invalid/github/sunbird-tools/sunbird?asset=site.tar.gz";
      flake = false;
    };
    sunbird-plugins = {
      url = "file+https://nix-obtainium.invalid/github/sunbird-tools/plugins?asset=external.json";
      flake = false;
    };
    taskexplorer = {
      url = "file+https://nix-obtainium.invalid/github/DavidXanatos/TaskExplorer?asset=TaskExplorer-*-linux-x86_64.tar.gz";
      flake = false;
    };
  };

  outputs =
    { self, nixpkgs, ... }@inputs:
    let
      system = "x86_64-linux";
      settings = import ./settings.nix;
      inherit (settings) username;
      pkgs = nixpkgs.legacyPackages.${system};

      mkHost =
        hostName:
        nixpkgs.lib.nixosSystem {
          inherit system;
          specialArgs = {
            inherit inputs system self;
            hostname = hostName;
          }
          // settings;
          modules = [
            ./${hostName}/system
            { home-manager.users.${username} = ./${hostName}/home; }
          ];
        };
    in
    {
      #? Приколюха чтобы сурсы флейков складывать в папку инпут, мб не нужно, потом уберу
      packages.${system} = {
        flakeInputs = pkgs.linkFarm "flake-inputs" (
          nixpkgs.lib.mapAttrsToList (name: input: {
            inherit name;
            path = input.outPath;
          }) (builtins.removeAttrs inputs [ "self" ])
        );
        sandbox-probe = self.nixosConfigurations.main.pkgs.sandbox.probe;
      };

      nixosConfigurations.main = mkHost "main";
      nixosConfigurations.laptop = mkHost "laptop";

      #? Залупа чтобы работал лангуаге сервер в хом менеджере
      homeConfigurations.nixd = inputs.home-manager.lib.homeManagerConfiguration {
        inherit pkgs;
        extraSpecialArgs = {
          inherit inputs system;
          hostname = "main";
        }
        // settings;
        modules = [
          ./main/home
          # home.nix не задаёт username/homeDirectory (в реальной системе их ставит
          # NixOS-интеграция home-manager). Для standalone-конфига они обязательны,
          # но на .options не влияют — поэтому значения фейковые.
          {
            home.username = "nixd";
            home.homeDirectory = "/nixd";
          }
        ];
      };

      formatter.${system} = pkgs.nixfmt-tree;
    };
}
