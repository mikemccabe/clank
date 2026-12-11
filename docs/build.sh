#!/bin/sh
# Builds index.html, the GitHub Pages copy of ../README.md, in the author's
# house page style: html-page is pandoc with a template and a filter that are
# not part of this repo. README.md is the source; edit that, then rebuild.
cd "$(dirname "$0")" &&
  html-page ../README.md -f gfm --metadata-file meta.yaml --toc -o index.html
