{inputs, ...}: {
  # Overlay custom derivations into nixpkgs so you can use pkgs.<name>
  additions = final: _prev:
    import ../pkgs {
      pkgs = final;
      inputs = inputs;
    };

  # https://wiki.nixos.org/wiki/Overlays
  modifications = final: prev: {
    nur = inputs.nur.overlays.default;
    stable = import inputs.nixpkgs-stable {
      system = final.stdenv.hostPlatform.system;
      config.allowUnfree = true;
    };
    # Test suites broken on current unstable, so these aren't cached by Hydra:
    # - pyrate-limiter 4.5.0 (lutris -> moddb): timing/redis-sensitive tests
    #   fail nondeterministically under parallel load.
    # - pyopenjtalk-plus (piper-tts): one test matches an old TypeError message.
    pythonPackagesExtensions =
      prev.pythonPackagesExtensions
      ++ [
        (_pyFinal: pyPrev: {
          pyrate-limiter = pyPrev.pyrate-limiter.overridePythonAttrs (_old: {
            doCheck = false;
          });
          pyopenjtalk-plus = pyPrev.pyopenjtalk-plus.overridePythonAttrs (old: {
            disabledTests =
              (old.disabledTests or [])
              ++ ["test_run_njd_from_mecab_invalid_input_should_not_break_next_call"];
          });
        })
      ];
    # Lutris 0.5.23 (released 2026-11-25) is on nixpkgs master but hasn't
    # reached nixos-unstable yet. Drop this once the flake's nixpkgs has it.
    lutris-unwrapped = prev.lutris-unwrapped.overrideAttrs (old:
      assert prev.lib.versionOlder old.version "0.5.23"; rec {
        version = "0.5.23";
        src = prev.fetchFromGitHub {
          owner = "lutris";
          repo = "lutris";
          tag = "v${version}";
          hash = "sha256-3kR7I9vG7bWbuqn5luomn3f6nuJIc+9z90NLXRFolRY=";
        };
      });
    # khal (DMS calendar events) declares a `man` output, but sphinxHook only
    # runs the html builder now, so the build fails on the missing output.
    khal = prev.khal.overrideAttrs (old: {
      outputs = builtins.filter (o: o != "man") old.outputs;
      sphinxBuilders = ["html"];
    });
    # Nixpkgs 0.15.0 predates Hyprland’s Lua socket dispatch protocol; workspace
    # clicks/scroll still send `dispatch workspace …` and silently do nothing.
    # https://github.com/Alexays/Waybar/commit/e17c0d9f0a73acc370df60ec8c532b1ed2385c73
    #
    # Upstream’s libcava.wrap expects `subprojects/cava-0.10.7`; nixpkgs’
    # postUnpack still used `cava-0.10.7-beta`, so we vendor the matching tree.
    waybar = let
      cavaWaybar = prev.fetchFromGitHub {
        owner = "LukashonakV";
        repo = "cava";
        rev = "0.10.7";
        hash = "sha256-zkyj1vBzHtoypX4Bxdh1Vmwh967DKKxN751v79hzmgQ=";
      };
    in
      prev.waybar.overrideAttrs (_oldAttrs: {
        src = prev.fetchFromGitHub {
          owner = "Alexays";
          repo = "Waybar";
          rev = "e17c0d9f0a73acc370df60ec8c532b1ed2385c73";
          hash = "sha256-p5iqMo4JPhbukRqPlYjciaU89wRPDmWSUY9NkxywI+k=";
        };
        postUnpack = ''
          pushd "$sourceRoot"
          cp -R --no-preserve=mode,ownership ${cavaWaybar} subprojects/cava-0.10.7
          patchShebangs .
          popd
        '';
      });
  };
}
