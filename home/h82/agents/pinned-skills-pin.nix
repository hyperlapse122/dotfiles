# Published skills installed unchanged. Each upstream names its flake input,
# the ref flake.nix pins it to (a tag, or the commit itself when upstream has
# no tag), and `expectedRev`, the commit that ref is expected to name:
# tests/pinned-skills.nix compares it with flake.lock, so a moved tag fails a
# check instead of arriving as a lock diff.
#
# A skill is installed under its SKILL.md frontmatter name, copied from `path`
# in the input. `files` limits the copy to the entries upstream ships as the
# skill, for a repository whose root holds other files too; without it the
# whole directory is copied. Entries with `mobile = true` live under
# mobile-lenses as references with renamed entry files. `license` is the license
# file copied beside the skill, relative to the input root, or null when
# upstream has none and `licenseSource` says where its license is declared.
{
  upstreams = [
    {
      input = "modern-web-guidance";
      ref = "v1.0.5";
      expectedRev = "f86bda736bdb4cf7391e097b74adb0c2c8b700d0";
      skills = [
        {
          name = "modern-web-guidance";
          path = "skills/modern-web-guidance";
          license = "LICENSE";
        }
      ];
    }
    {
      input = "anthropic-skills";
      ref = "c82f95bc9d46711013adb11f692bcd915f559ce0";
      expectedRev = "c82f95bc9d46711013adb11f692bcd915f559ce0";
      skills = [
        {
          name = "frontend-design";
          path = "skills/frontend-design";
          license = "skills/frontend-design/LICENSE.txt";
        }
      ];
    }
    {
      input = "vercel-agent-skills";
      ref = "agent-skills-18e8440f8e9eebe072fe1617bf19af957e942a97";
      expectedRev = "18e8440f8e9eebe072fe1617bf19af957e942a97";
      skills = map (skill: skill // { license = null; }) [
        {
          name = "web-design-guidelines";
          path = "skills/web-design-guidelines";
        }
        {
          name = "vercel-react-best-practices";
          path = "skills/react-best-practices";
        }
        {
          name = "vercel-composition-patterns";
          path = "skills/composition-patterns";
        }
        {
          name = "vercel-react-native-skills";
          path = "skills/react-native-skills";
          mobile = true;
        }
      ];
      licenseSource = "MIT, declared in the License section of README.md; the repository has no license file";
    }
    {
      input = "expo-skills";
      ref = "759923e0f388dbdab41d014a47fbf87a74bf6621";
      expectedRev = "759923e0f388dbdab41d014a47fbf87a74bf6621";
      skills =
        map
          (name: {
            inherit name;
            path = "plugins/expo/skills/${name}";
            license = "LICENSE";
            mobile = true;
          })
          [
            "expo-native-ui"
            "expo-design-system"
            "expo-upgrade"
            # expo-native-ui tells agents to load these four.
            "expo-ui"
            "expo-animation"
            "expo-router"
            "expo-data-fetching"
          ];
    }
    {
      input = "playwright-best-practices-skill";
      ref = "0b75b5835a87de1fdd202ba965f3bc5a27738fdf";
      expectedRev = "0b75b5835a87de1fdd202ba965f3bc5a27738fdf";
      skills = [
        {
          name = "playwright-best-practices";
          path = "playwright-best-practices";
          license = "LICENSE.md";
        }
      ];
    }
    {
      input = "ux-writing-skill";
      ref = "v1.5.0";
      expectedRev = "ee8206f22451fdbac8037b1ffb86c849d3cb8c61";
      skills = [
        {
          name = "ux-writing";
          path = ".";
          # The set build-skill.sh packages as the skill.
          files = [
            "SKILL.md"
            "docs"
            "examples"
            "references"
            "templates"
          ];
          license = "LICENSE";
        }
      ];
    }
    {
      input = "kergoth-dotfiles";
      ref = "aa4333fce85b8a971ae2b3ffefc0da64f05c1d30";
      expectedRev = "aa4333fce85b8a971ae2b3ffefc0da64f05c1d30";
      skills = [
        {
          name = "cli-design";
          path = "home/dot_agents/skills/cli-design";
          license = "LICENSE.md";
        }
      ];
    }
    {
      input = "caldo-skills";
      ref = "d5b68dace378219890d821adb3685538e2c69b04";
      expectedRev = "d5b68dace378219890d821adb3685538e2c69b04";
      skills =
        map
          (name: {
            inherit name;
            path = "skills/${name}";
            license = "LICENSE";
          })
          [
            "untangle-codebase"
            "prune-tests"
          ];
    }
    {
      input = "swiftui-pro-skill";
      ref = "f2920b63995263f57b3e198674e89a602efba6d2";
      expectedRev = "f2920b63995263f57b3e198674e89a602efba6d2";
      skills = [
        {
          name = "swiftui-pro";
          path = "swiftui-pro";
          license = "LICENSE";
          mobile = true;
        }
      ];
    }
    {
      input = "dimillian-skills";
      ref = "05ba982bfeb0d77d3c97d4542b0ee15034d05f84";
      expectedRev = "05ba982bfeb0d77d3c97d4542b0ee15034d05f84";
      skills =
        map
          (name: {
            inherit name;
            path = name;
            license = "LICENSE";
            mobile = true;
          })
          [
            "swiftui-ui-patterns"
            "swiftui-liquid-glass"
            "swiftui-performance-audit"
          ];
    }
    {
      input = "chrisbanes-skills";
      ref = "2026.12.28";
      expectedRev = "bc640cd950632ed4119c2e8762692adea8383c7b";
      # The six link to one another by relative path.
      skills =
        map
          (name: {
            inherit name;
            path = "skills/${name}";
            license = "LICENSE";
            mobile = true;
          })
          [
            "compose-state-and-effects"
            "compose-component-design"
            "compose-animations"
            "compose-focus-navigation"
            "compose-ui-testing-patterns"
            "compose-performance"
          ];
    }
    {
      input = "android-skills";
      ref = "v1.0.29";
      expectedRev = "c3391a1fd07434c7d4e4b34838cbca26e5f569d0";
      skills =
        map
          (
            skill:
            skill
            // {
              license = "LICENSE.txt";
              mobile = true;
            }
          )
          [
            {
              name = "jetpack-compose-performance";
              path = "jetpack-compose/jetpack-compose-performance";
            }
            {
              name = "adaptive";
              path = "jetpack-compose/adaptive";
            }
            {
              name = "edge-to-edge";
              path = "system/edge-to-edge";
            }
            # adaptive requires Navigation 3 and sends agents to this one.
            {
              name = "navigation-3";
              path = "navigation/navigation-3";
            }
          ];
    }
  ];

  # impeccable contributes its lens references, from the tree its build
  # renders for plugins, inside the local design-lenses skill. Its SKILL.md,
  # scripts, agents, and workflow references (init, document, live, hooks,
  # doctor, routing, shape, new-work, and the like) are not installed.
  impeccable = {
    input = "impeccable";
    ref = "skill-v4.13.20";
    expectedRev = "d2467a4db581015a38ace64c73ed188ce4e1fd00";
    referencePath = "plugin/skills/impeccable/reference";
    references = [
      "adapt.md"
      "adapt.native.md"
      "android.md"
      "animate.md"
      "audit.md"
      "audit.native.md"
      "bolder.md"
      "clarify.md"
      "colorize.md"
      "craft-floor.md"
      "delight.md"
      "distill.md"
      "harden.md"
      "ios.md"
      "layout.md"
      "mode-operate.md"
      "mode-persuade.md"
      "mode-read.md"
      "onboard.md"
      "operate.md"
      "optimize.md"
      "polish.md"
      "quieter.md"
      "typeset.md"
    ];
    license = "LICENSE";
    notice = "NOTICE.md";
  };
}
