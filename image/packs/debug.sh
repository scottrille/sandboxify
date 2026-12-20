# description: C compiler and debuggers: gcc, make, gdb, gdbserver, strace, ltrace, valgrind
# libc6-dev has the C headers; libc6-dbg has the symbols valgrind and gdb use for libc.
apt-get install -y --no-install-recommends \
    gcc libc6-dev make gdb gdbserver strace ltrace valgrind libc6-dbg

# The sandbox cannot switch off address randomisation or reach a debuginfod
# server, so stop gdb trying (and asking a question) on every run.
cat >> /etc/gdb/gdbinit <<'GDB'
set debuginfod enabled off
set disable-randomization off
GDB
