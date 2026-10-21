{ pkgs, ... }:

{
  environment.systemPackages = with pkgs; [
    # Kompilatory i narzędzia dla C++
    gcc
    gnumake
    cmake
    gdb

    # Edytor VS Code z preinstalowanymi wtyczkami
    (vscode-with-extensions.override {
      vscodeExtensions = with vscode-extensions; [
        bbenoist.nix               # Składnia Nix
        ms-vscode.cpptools         # C/C++ Intellisense
        ms-vscode.cmake-tools      # Obsługa CMake
        zhuangtongfa.material-theme # Motyw One Dark Pro
      ];
    })
  ];
}