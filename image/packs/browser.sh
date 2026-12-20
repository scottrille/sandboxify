# description: headless Chromium and Firefox with Playwright, for testing web pages and browser code (adds node)
# requires: node
# Playwright's own browser builds: Ubuntu packages its browsers as snaps,
# which do not run in a container.
export PLAYWRIGHT_BROWSERS_PATH=/opt/playwright
npm install -g playwright @playwright/test
playwright install --with-deps chromium firefox
rm -rf /root/.npm /root/.cache

# Login shells find the browsers and the globally installed packages.
cat > /etc/profile.d/browser.sh <<'PROFILE'
export PLAYWRIGHT_BROWSERS_PATH=/opt/playwright
export PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD=1
export NODE_PATH="/usr/local/lib/node_modules${NODE_PATH:+:$NODE_PATH}"
PROFILE

# "chromium" and "firefox" commands for use without Playwright. Chromium's
# own sandbox needs privileges the container does not give, so it is off.
chrome=$(ls /opt/playwright/chromium-*/chrome-linux*/chrome | head -n 1)
fox=$(ls /opt/playwright/firefox-*/firefox/firefox | head -n 1)
printf '#!/bin/sh\nexec %s --no-sandbox --disable-dev-shm-usage "$@"\n' "$chrome" > /usr/local/bin/chromium
printf '#!/bin/sh\nexec %s "$@"\n' "$fox" > /usr/local/bin/firefox
chmod 0755 /usr/local/bin/chromium /usr/local/bin/firefox
chromium --version
