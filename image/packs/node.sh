# description: Node.js 26 (LTS) with npm, TypeScript, Vite, React, ws and Fastify; see "nodelink -h"
# From nodejs.org rather than Ubuntu, whose Node.js is an old release.
NODE_MAJOR=26
case "$(dpkg --print-architecture)" in
amd64) arch=x64 ;;
arm64) arch=arm64 ;;
*) echo "node pack: unsupported architecture" >&2; exit 1 ;;
esac
apt-get install -y --no-install-recommends libatomic1
base=https://nodejs.org/dist/latest-v$NODE_MAJOR.x
cd /tmp
curl -fsSLO "$base/SHASUMS256.txt"
file=$(grep -o "node-v[0-9.]*-linux-$arch\.tar\.gz" SHASUMS256.txt | head -n 1)
curl -fsSLO "$base/$file"
grep " $file\$" SHASUMS256.txt | sha256sum -c -
tar -xzf "$file" -C /usr/local --strip-components=1 --no-same-owner \
    --anchored --no-wildcards-match-slash \
    --exclude='*/CHANGELOG.md' --exclude='*/README.md' --exclude='*/LICENSE'
rm -f "$file" SHASUMS256.txt
node --version
npm --version

# A stock set of packages, installed in the image so that a sandbox without
# internet access has them.
# The @types packages are what TypeScript needs to check code that uses the others.
npm install -g typescript vite react react-dom @vitejs/plugin-react ws fastify \
    @types/node @types/react @types/react-dom @types/ws
rm -rf /root/.npm

# The system is read-only, so "npm install -g" in a sandbox goes to the home
# directory. NODE_PATH lets require() find packages in both places.
cat > /etc/profile.d/node.sh <<'EOF'
export NPM_CONFIG_PREFIX="$HOME/.npm-global"
export PATH="$HOME/.npm-global/bin:$PATH"
export NODE_PATH="$HOME/.npm-global/lib/node_modules:/usr/local/lib/node_modules"
EOF

# "import" and bundlers ignore NODE_PATH and look in ./node_modules only.
cat > /usr/local/bin/nodelink <<'EOF'
#!/bin/bash
# nodelink - use the packages installed in the image from a project folder.
G=/usr/local/lib/node_modules
list() { (cd "$G" && ls -d [!@]* @*/* 2>/dev/null | grep -vx -e npm -e corepack); }
case "${1:-}" in
-h | --help)
    cat <<USAGE
nodelink - link packages that are installed in the image into ./node_modules

  nodelink              link all of them
  nodelink <name>...    link only these, for example: nodelink react react-dom
  nodelink -l           list them

require() finds these packages from anywhere. "import", TypeScript and Vite
look in ./node_modules only, so run nodelink in the project folder first.
USAGE
    exit 0 ;;
-l) list; exit 0 ;;
esac
[ $# -gt 0 ] || set -- $(list)
for p in "$@"; do
    [ -d "$G/$p" ] || { echo "nodelink: '$p' is not installed in the image (nodelink -l)" >&2; exit 1; }
    mkdir -p "node_modules/$(dirname "$p")"
    [ -e "node_modules/$p" ] || ln -s "$G/$p" "node_modules/$p"
done
echo "linked into ./node_modules: $*"
EOF
chmod 0755 /usr/local/bin/nodelink
