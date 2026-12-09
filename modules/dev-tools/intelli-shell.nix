{
  config,
  inputs,
  ...
}:
let
  omniroute = "${
    inputs.nix-fleet.lib.serviceEndpoints.url config.fleet {
      service = "omniroute";
      endpoint = "api";
      via = "tailnet";
    }
  }/v1";

  catalogEntry = model: {
    provider = "openai";
    inherit model;
    url = omniroute;
    api_key_env = "OMNIROUTE_API_KEY";
  };
in
{
  flake.modules.homeManager.intelli-shell = _: {
    programs.intelli-shell = {
      enable = true;
      # nushell integration is inert; nushell is off.
      settings.ai = {
        enabled = true;
        models = {
          suggest = "coder-high";
          fix = "coder-high";
          import = "coder-high";
          completion = "budget";
          fallback = "budget";
        };
        catalog = {
          coder-high = catalogEntry "coder-high";
          budget = catalogEntry "budget";
        };
      };
    };
  };
}
