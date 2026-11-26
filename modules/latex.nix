{ pkgs, ... }:

let
  tex = pkgs.texliveMedium.withPackages (ps: with ps; [
    collection-langpolish
    koma-script
    ifoddpage
    changepage
    chngcntr
    algorithm2e
    relsize
    listings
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
    xifthen
    ifmtarg
  ]);
in
{
  # Local LaTeX live-preview toolchain (supports AGH agh-wi.cls, minted/pygments, algorithm2e, biblatex + Zathura)
  environment.systemPackages = with pkgs; [
    tex
    python3Packages.pygments
    zathura
  ];
}
