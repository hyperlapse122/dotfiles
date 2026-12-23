{ pkgs }:
{
  gradle = {
    publisher = "Gradle";
    licenses = [ "LICENSE" ];
    src = pkgs.fetchFromGitHub {
      owner = "gradle";
      repo = "gradle-skills";
      rev = "6d30a9c0dcf863a421f4a0895e34c6a40c844fb1";
      sha256 = "19nmh3xx1b0273dqm63s4cikgs1a436pxh1wnkqshvcak79c04rh";
    };
  };
  mcp = {
    publisher = "Model Context Protocol";
    licenses = [ "LICENSE" ];
    src = pkgs.fetchFromGitHub {
      owner = "modelcontextprotocol";
      repo = "typescript-sdk";
      rev = "c64fdd592c1ee7d4d18a463d73125ccb383b1db6";
      sha256 = "148dywypb0rf14miparkw6p4jcil8vp4rk5gjdqs3520isqr4wh2";
    };
  };
  dotnet = {
    publisher = "Microsoft .NET";
    licenses = [ "LICENSE" ];
    src = pkgs.fetchFromGitHub {
      owner = "dotnet";
      repo = "skills";
      rev = "33c0c744b09ba5c8c0f73b0ec12cbedbc8806412";
      sha256 = "08h0yqy19pwa0xbq78kpbc2ngs8s1a6gbib2slrzi1pimckw3nv0";
    };
  };
  redis = {
    publisher = "Redis";
    licenses = [ "LICENSE" ];
    src = pkgs.fetchFromGitHub {
      owner = "redis";
      repo = "agent-skills";
      rev = "74708dab4b3f81a9845803c3f642a4f7d443af69";
      sha256 = "00phf5a72irhcc40bdbg3zx9ilg20rq1rfd1h3ph1lpd9r6pyyjy";
    };
  };
  flux = {
    publisher = "Flux";
    licenses = [ "LICENSE" ];
    src = pkgs.fetchFromGitHub {
      owner = "fluxcd";
      repo = "agent-skills";
      rev = "bfacb2947586145ce78a6e4197ebe2105f54489c";
      sha256 = "16vsjcdlhf4n3zdkims38i4mdfczbirgwsk1b2fbkhk8plnz3qym";
    };
  };
  nvidia = {
    publisher = "NVIDIA";
    licenses = [
      "LICENSE-APACHE"
      "LICENSE-CC-BY-4.0"
    ];
    src = pkgs.fetchFromGitHub {
      owner = "NVIDIA";
      repo = "skills";
      rev = "6082b69f5fc93f713e7a5a59f6a54708e34bb82d";
      sha256 = "033wqykh7az0n5yy2hk6lmsy3hkj6q5kd22vvqzffxg65b7bjxb0";
    };
  };
  aws = {
    publisher = "AWS";
    licenses = [
      "LICENSE"
      "NOTICE"
    ];
    src = pkgs.fetchFromGitHub {
      owner = "aws";
      repo = "agent-toolkit-for-aws";
      rev = "429c89be26571692979c3f60ec0394ecdd38fca3";
      sha256 = "127kk2085zm0axn3r0zv0k7hxmaq8n9c40bj3hy0h47cn98yw5ia";
    };
  };
  a2ui = {
    publisher = "A2UI";
    licenses = [ "LICENSE" ];
    src = pkgs.fetchFromGitHub {
      owner = "google";
      repo = "A2UI";
      rev = "918498f292a16bbe205b2b3df3725002d46cf17b";
      sha256 = "1j0nvqjqj0z38s994fnd462sb9k8zmbmw38z1x1yl0w3rsdhhx76";
    };
  };
  cloudflare = {
    publisher = "Cloudflare";
    licenses = [ "LICENSE" ];
    src = pkgs.fetchFromGitHub {
      owner = "cloudflare";
      repo = "skills";
      rev = "632f781b4a1f889050af7dbf70e83375135ba1ad";
      sha256 = "06pf002hzwhf4pwhk33gdkbsb1nqmpqxq487lkpfvxnv3h5n9qgv";
    };
  };
  flutter = {
    publisher = "Flutter";
    licenses = [ "LICENSE" ];
    src = pkgs.fetchFromGitHub {
      owner = "flutter";
      repo = "agent-plugins";
      rev = "4525385100af3536abbe04230bcf2fea265ae56d";
      sha256 = "0dakk6pacrhhw3z4pcf7qddk73919d2wdv7dqa4an8xqziqb83i8";
    };
  };
  dart = {
    publisher = "Dart";
    licenses = [ "LICENSE" ];
    src = pkgs.fetchFromGitHub {
      owner = "dart-lang";
      repo = "skills";
      rev = "f8b0bb938461e87c0fd0bd440f9777b7febc6c76";
      sha256 = "14843jbyf5l45fvgq3w10ivz379i28i6dg1229pxi3s2pdas2gsg";
    };
  };
  fastmcp = {
    publisher = "FastMCP";
    licenses = [ "LICENSE" ];
    src = pkgs.fetchFromGitHub {
      owner = "PrefectHQ";
      repo = "fastmcp";
      rev = "d21576598b680c92ad6cc45e50eac46f71b9c8bd";
      sha256 = "1j3k2jcdz8kxxvsyfzcnxs4hzy26li9l2f6mwkjh749spk0pkp90";
    };
  };
  docker = {
    publisher = "Docker";
    licenses = [ "LICENSE" ];
    src = pkgs.fetchFromGitHub {
      owner = "docker";
      repo = "skills";
      rev = "80c327c9d2303393b0604aa04a61bfe84bb0e739";
      sha256 = "101q92zdpvr1iqn5yn11f86sad7s8kj025lfjs2j1vm594nyh5p4";
    };
  };
  grafana = {
    publisher = "Grafana";
    licenses = [ "LICENSE" ];
    src = pkgs.fetchFromGitHub {
      owner = "grafana";
      repo = "skills";
      rev = "8fb72a527961f05e708f53d2a0500709e12d7970";
      sha256 = "1mchmmwivwhxmzapnnhzp5hx6gdh2gyxmc1zlfgfwn29wrbrh1rw";
    };
  };
  terraform = {
    publisher = "HashiCorp";
    licenses = [ "LICENSE" ];
    src = pkgs.fetchFromGitHub {
      owner = "hashicorp";
      repo = "agent-skills";
      rev = "5e30fa5c867ba6777c37e4206babfd08049c396f";
      sha256 = "1ygvscn0x8djgr7a4ckcjv8grfnvhdyfqcj7l4fh9ik15ia6han7";
    };
  };
  hono = {
    publisher = "Hono";
    licenses = [ "LICENSE" ];
    src = pkgs.fetchFromGitHub {
      owner = "honojs";
      repo = "skills";
      rev = "e54ce51f6effaeb574ebd2629e89e086e14a2db3";
      sha256 = "0v8j3pmkfihjkcd7nw5263bcxq1ph908pw65vy5l3vc3sy8akyyy";
    };
  };
  nestjs = {
    publisher = "NestJS";
    licenses = [ "LICENSE" ];
    src = pkgs.fetchFromGitHub {
      owner = "nestjs";
      repo = "agent-skills";
      rev = "5e70f0b0b142d79a3da6004b0e6fd09fb8c260d9";
      sha256 = "0fhnw0kmazw5n5zb9qj2myxgvzs6697wdsc9fhjkaj4iyjhyipyh";
    };
  };
  playwright = {
    publisher = "Microsoft Playwright";
    licenses = [ "LICENSE" ];
    src = pkgs.fetchFromGitHub {
      owner = "microsoft";
      repo = "playwright-cli";
      rev = "e21cc1fbaaff0f57dedc4e1a07f174978f729403";
      sha256 = "1acr5fw6f8jjpm4i6szx48lp097zfz6vd7z1gig10ifxds6xbdca";
    };
  };
  confluent = {
    publisher = "Confluent";
    licenses = [ "LICENSE" ];
    src = pkgs.fetchFromGitHub {
      owner = "confluentinc";
      repo = "agent-skills";
      rev = "e127e024075414d3dcf06a33f5dfd9306d99ca98";
      sha256 = "1qzwmnnh1w12wmvw9935mmjvngdaj2fnq84lkpks9qlp21drp925";
    };
  };
  gitlab = {
    publisher = "GitLab";
    licenses = [ "LICENSE" ];
    src = pkgs.fetchzip {
      url = "https://gitlab.com/gitlab-org/ci-cd/gitlab-ci-skill/-/archive/c3fb60fa982cf5db3510b8b65300a0f23a3c6e34/gitlab-ci-skill-c3fb60fa982cf5db3510b8b65300a0f23a3c6e34.tar.gz";
      sha256 = "01wxz9q9irm3i7g3sq0vbk7slhf1j2akbq9fxming2mb3yscnxll";
    };
  };
}
