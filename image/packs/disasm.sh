# description: disassemblers and a decompiler: ndisasm, radare2 (r2) and Ghidra (analyzeHeadless); large
# nasm provides ndisasm.
apt-get install -y --no-install-recommends nasm radare2

# Ghidra, a reverse-engineering suite with a decompiler. It is a Java program
# and compiles its scripts at run time, so it needs a JDK, not only a JRE.
# Ghidra 12 needs JDK 25; the release's Ghidra/application.properties says which.
# To move to another release, change the three values; the checksum is in the
# release notes at https://github.com/NationalSecurityAgency/ghidra/releases
GHIDRA_BUILD=Ghidra_12.2_build
GHIDRA_ZIP=ghidra_12.2_PUBLIC_20261016.zip
GHIDRA_SHA256=2c2cd776db3c1f6a097ba418922378ac3649cadd5e844a6f5f088ae628a7be67
apt-get install -y --no-install-recommends openjdk-25-jdk-headless unzip
cd /tmp
curl -fsSLO "https://github.com/NationalSecurityAgency/ghidra/releases/download/$GHIDRA_BUILD/$GHIDRA_ZIP"
echo "$GHIDRA_SHA256  $GHIDRA_ZIP" | sha256sum -c -
unzip -q "$GHIDRA_ZIP" -d /opt
rm -f "$GHIDRA_ZIP"
mv /opt/ghidra_*_PUBLIC /opt/ghidra
# The manuals are for the graphical program, which a headless JDK cannot run.
rm -rf /opt/ghidra/docs /opt/ghidra/Ghidra/Features/*/data/*.pdf

printf '#!/bin/sh\nexec /opt/ghidra/support/analyzeHeadless "$@"\n' > /usr/local/bin/analyzeHeadless
chmod 0755 /usr/local/bin/analyzeHeadless
