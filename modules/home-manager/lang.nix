{ pkgs, ... }:
{
  home.packages = with pkgs; [
    (python3.withPackages (p: [
      p.debugpy
      p.defusedxml
    ]))
    gnumake
    cmake
    gcc
    gdb
    nodejs
    jdk21
    maven
    rustc
    cargo
    typescript
  ];

  home.sessionVariables = {
    JAVA8_HOME = "${pkgs.jdk8}/lib/openjdk";
    JAVA25_HOME = "${pkgs.jdk25}/lib/openjdk";
  };

  home.file = {
    ".local/lib/openjdk8".source = "${pkgs.jdk8}/lib/openjdk";
    ".local/lib/openjdk25".source = "${pkgs.jdk25}/lib/openjdk";
    ".m2/toolchains.xml".text = ''
      <?xml version="1.0" encoding="UTF-8"?>
      <toolchains>
        <!-- JDK toolchains -->
        <toolchain>
          <type>jdk</type>
          <provides>
            <version>8</version>
          </provides>
          <configuration>
            <jdkHome>${pkgs.jdk8}/lib/openjdk</jdkHome>
          </configuration>
        </toolchain>
      </toolchains>
    '';
    ".m2/settings.xml".text = ''
      <settings>
          <mirrors>
              <mirror>
                  <id>maven-default-http-blocker</id>
                  <mirrorOf>dummy</mirrorOf>
                  <name>Dummy mirror to override default blocking mirror that blocks http</name>
                  <url>http://0.0.0.0/</url>
              </mirror>
          </mirrors>
      </settings>
    '';
  };
}
