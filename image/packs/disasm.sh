# description: disassemblers and a decompiler: ndisasm, radare2 (r2) and Ghidra; see "ghidra-decompile -h" (large)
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

# A Ghidra script that writes the decompiler's output for every function.
mkdir -p /opt/ghidra-scripts
cat > /opt/ghidra-scripts/DecompileAll.java <<'JAVA'
// Writes C-like pseudocode for every function in the program to one file.
// Script argument: the output file (default <program name>.c).
//@category Analysis
import java.io.FileWriter;
import java.io.PrintWriter;

import ghidra.app.decompiler.DecompInterface;
import ghidra.app.decompiler.DecompileResults;
import ghidra.app.script.GhidraScript;
import ghidra.program.model.listing.Function;
import ghidra.program.model.listing.FunctionIterator;

public class DecompileAll extends GhidraScript {
    @Override
    public void run() throws Exception {
        String[] args = getScriptArgs();
        String out = args.length > 0 ? args[0] : currentProgram.getName() + ".c";
        DecompInterface decomp = new DecompInterface();
        decomp.openProgram(currentProgram);
        int done = 0, failed = 0;
        try (PrintWriter w = new PrintWriter(new FileWriter(out))) {
            FunctionIterator it = currentProgram.getFunctionManager().getFunctions(true);
            while (it.hasNext() && !monitor.isCancelled()) {
                Function f = it.next();
                DecompileResults r = decomp.decompileFunction(f, 60, monitor);
                w.println("// ---- " + f.getEntryPoint() + "  " + f.getName());
                if (r != null && r.decompileCompleted()) {
                    w.println(r.getDecompiledFunction().getC());
                    done++;
                } else {
                    w.println("// not decompiled: " + (r == null ? "no result" : r.getErrorMessage()));
                    w.println();
                    failed++;
                }
            }
        } finally {
            decomp.dispose();
        }
        println("DecompileAll: wrote " + done + " functions to " + out + " (" + failed + " not decompiled)");
    }
}
JAVA

cat > /usr/local/bin/ghidra-decompile <<'SH'
#!/bin/bash
# ghidra-decompile - decompile a whole program with Ghidra, without its GUI.
LOG=/tmp/ghidra-decompile.log
if [ $# -lt 1 ] || [ "$1" = -h ] || [ "$1" = --help ]; then
    cat <<USAGE
ghidra-decompile - decompile a program to C-like pseudocode with Ghidra

  ghidra-decompile <program> [out.c] [analyzeHeadless options...]

Imports the program, runs Ghidra's analysis, and writes every function to
out.c (default: <program>.c in the current folder). Ghidra's own output goes
to $LOG. It can take minutes for a program of a few megabytes.

If Ghidra picks the wrong format or processor, say which one, for example:
  ghidra-decompile prog.bin out.c -loader BinaryLoader -processor x86:LE:16:Real\\ Mode

For anything else use Ghidra directly: analyzeHeadless (in /opt/ghidra/support),
with scripts given by -postScript; /opt/ghidra-scripts/DecompileAll.java is
the script this command runs.
USAGE
    [ $# -ge 1 ]
    exit
fi
prog=$1
[ -f "$prog" ] || { echo "ghidra-decompile: no file '$prog'" >&2; exit 1; }
shift
out="$(basename "$prog").c"
case "${1:-}" in -*) ;; ?*) out=$1; shift ;; esac
out=$(realpath -m "$out")
# The project is scratch space. It goes in the home directory because /tmp is
# small, and not in a hidden folder because Ghidra refuses those.
proj=$(mktemp -d -p "$HOME" ghidra-decompile.XXXXXX)
trap 'rm -rf "$proj"' EXIT
rm -f "$out"
/opt/ghidra/support/analyzeHeadless "$proj" scratch -import "$prog" "$@" \
    -scriptPath /opt/ghidra-scripts -postScript DecompileAll.java "$out" >"$LOG" 2>&1
if [ -s "$out" ]; then
    grep -o 'DecompileAll: wrote[^)]*)' "$LOG" | tail -n 1
else
    echo "ghidra-decompile: nothing was written; the end of $LOG:" >&2
    tail -n 15 "$LOG" >&2
    exit 1
fi
SH
chmod 0755 /usr/local/bin/ghidra-decompile
