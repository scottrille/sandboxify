# description: Wine 9 for Windows programs; add "display" for graphical ones (large; needs a disk of 2G or more)
# wine32 needs the i386 architecture and is what runs 32-bit .exe files.
dpkg --add-architecture i386
apt-get update
apt-get install -y --no-install-recommends wine wine64 wine32:i386
