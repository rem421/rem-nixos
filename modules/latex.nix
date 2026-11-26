{ pkgs, ... }:

let
  tex = pkgs.texliveMedium.withPackages (ps: with ps; [
    collection-langpolish
    latexmk
    minted
    fvextra
    upquote
    catchfile
    xstring
    framed
    float
    nomencl
    pgf
    biblatex
    biber
    csquotes
    caption
    siunitx
    booktabs
    enumitem
    comment
    tcolorbox
    pdfpages
    microtype
    titlesec
    fancyhdr
    multirow
  ]);
in
{
  # Local LaTeX live-preview toolchain (with Pygments for minted + Zathura auto-reloading PDF viewer)
  environment.systemPackages = with pkgs; [
    tex
    python3Packages.pygments
    zathura
  ];
}
