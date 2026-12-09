# description: Node.js 26 (LTS) with npm and npx; "npm install -g" goes to ~/.npm-global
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

# The system is read-only, so global npm packages go in the home directory.
cat > /etc/profile.d/node.sh <<'EOF'
export NPM_CONFIG_PREFIX="$HOME/.npm-global"
export PATH="$HOME/.npm-global/bin:$PATH"
EOF
