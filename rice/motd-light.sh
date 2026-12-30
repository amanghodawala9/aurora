
# aurora-rice: glow assumes a dark terminal, which is unreadable in light themes
if [ "$(awk -F'\t' -v id="$(kreadconfig6 --file kdeglobals --group KDE --key LookAndFeelPackage 2> /dev/null)" \
  '$4 == id { print $3 }' "${RICE_DATA:-/usr/share/aurora-rice}/themes.tsv")" = light ]; then
  glow() { command glow -s light "$@"; }
fi
