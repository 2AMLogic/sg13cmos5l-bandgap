#!/usr/bin/env bash
# One schematic AC probe at the committed grid's binding PSRR corner.
set -euo pipefail
bench=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(cd "$bench/../.." && pwd)
source "$root/sim/env.sh"
source "$root/sim/runner-lib.sh"
cm5_gate stability ngspice patch
cm5_bench_osdi_gate stability "$bench/bench.json"
mkdir -p "$root/sim/build" "$bench/records"
work=$(mktemp -d "$root/sim/build/stability.XXXXXX")
trap 'rm -rf "$work"' EXIT
cm5_record_path stability "$root" "$bench/records" .stability
cm5_stage_dut stability "$root" "$work" "$bench/amplifier.patch"
cd "$work"
# Bring the drive and load sides of the feedback connection out of the staged top.
# The injection sources have zero DC value, so the operating point stays closed-loop.
python3 -I - <<'PY'
from pathlib import Path
p = Path("bandgap_top.spice")
text = p.read_text()
amp = "Xx2 sns2 sns1 vss fb vdd bandgap_amp"
top = ".subckt sg13cmos5l_bandgap_top vdd vref vss"
if text.count(amp) != 1 or text.count(top) != 1:
    raise SystemExit("expected one amplifier output and one top-level wrapper")
Path("probe.spice").write_text(text.replace(amp, amp.replace(" fb ", " drive "))
                               .replace(top, top + " drive fb"))
PY
cat > corner.cir <<SPICE
.lib "$CM5_NGSPICE_MODELS/cornerMOShv.lib" mos_ss
.lib "$CM5_NGSPICE_MODELS/cornerRES.lib" res_wcs
.lib "$CM5_NGSPICE_MODELS/cornerPNP.lib" wcs
.temp 125
.options rshunt=1e9 gmin=1e-9 reltol=1e-8 vntol=1e-10 abstol=1e-14
.global sub!
Vsub sub! 0 dc 0
SPICE
# Cross-check the AC result on the original closed-loop candidate, without injection ports.
cat > ringing.cir <<'SPICE'
Closed-loop candidate response to a 1 uV supply pulse
.include "corner.cir"
.include "bandgap_top.spice"
Vdd vdd 0 dc 2.97 ac 1 pulse(2.97 2.970001 50n 1n 1n 5n 10u)
Xdut vdd vref 0 sg13cmos5l_bandgap_top
.end
SPICE
cat > probe.cir <<SPICE
SG13CMOS5L candidate stability, wcs / 2.970 V / 125 C
.include "corner.cir"
.include "probe.spice"
Vdd vdd 0 dc 2.97 ac 0
Xdut vdd vref 0 drive fb sg13cmos5l_bandgap_top
Vdrive inj drive dc 0 ac 1
Vload inj fb dc 0
Itest 0 inj dc 0 ac 0
.control
pre_osdi $CM5_OSDI_DIR/psp103.osdi
pre_osdi $CM5_OSDI_DIR/r3_cmc.osdi
set wr_singlescale
set numdgt=12
ac dec 60 1 10G
let tv = -v(drive)/v(fb)
alter @vdrive[acmag] = 0
alter @itest[acmag] = 1
ac dec 60 1 10G
let ti = i(Vdrive)/i(Vload)
let gain = (ac1.tv*ti-1)/(ac1.tv+ti+2)
let gain_db = db(gain)
let phase_deg = cph(gain)*180/pi
wrdata loop.dat gain_db phase_deg
source ringing.cir
op
let iq = -i(Vdd)
let required = @n.xdut.xx1.xm3.nsg13_hv_pmos[gds]/@n.xdut.xx1.xm3.nsg13_hv_pmos[gm]
wrdata bias.dat v(vref) iq required
ac lin 1 1 1
let psrr_db = -db(v(vref))
let delivered = real(v(xdut.fb))-1
wrdata supply.dat psrr_db delivered
tran 0.25n 1u 0 0.25n
meas tran early pp v(vref) from=80n to=180n
meas tran late pp v(vref) from=800n to=1u
echo \$&early \$&late > ringing.dat
quit
.endc
.end
SPICE
ngspice -n -b probe.cir > probe.log 2>&1 || { cat probe.log >&2; exit 5; }
if [[ ! -s bias.dat || ! -s loop.dat || ! -s supply.dat || ! -s ringing.dat ]]; then
  cat probe.log >&2
  exit 5
fi
python3 -I - "$root/sim/tools" "$REC" "$SHA" "$CM5_PDK_REVISION" "$NGSPICE_VERSION" \
    "$CM5_DUT_SHA256" "$bench" "$STAMP" <<'PY'
import math
import sys
from pathlib import Path

tools, record, sha, pin, ngspice, dut_hash, bench, stamp = sys.argv[1:]
sys.path.insert(0, tools)
from cm5_record import sha256, write_record

def rows(path):
    data = [[float(v) for v in line.split()] for line in Path(path).read_text().splitlines()]
    if any(not math.isfinite(v) for row in data for v in row):
        raise SystemExit(f"{path} contains a nonfinite measurement")
    return data

(_, vref, iq, required), = rows("bias.dat")
(_, psrr, delivered), = rows("supply.dat")
(early, late), = rows("ringing.dat")
loop = rows("loop.dat")
crossings = [(a, b) for a, b in zip(loop, loop[1:]) if (a[1] > 0) != (b[1] > 0)]
if (len(loop) != 601 or loop[0][1] <= 0 or abs(loop[0][2]) >= 90
        or len(crossings) != 1 or not 0.5 < vref < 2.0 or required <= 0):
    raise SystemExit("expected a biased reference, negative feedback and one unity crossing")
(f1, g1, p1), (f2, g2, p2) = crossings[0]
fraction = g1 / (g1 - g2)
result = {
    "bench": "closed-loop-psrr-cand/probe-stability.sh", "label": "SIMULATED",
    "timestamp_utc": stamp, "repo_git_sha": sha, "pdk_revision": pin,
    "ngspice": ngspice, "corner_id": "wcs/2.970V/125C", "staged_dut_sha256": dut_hash,
    "probe_source_sha256": sha256(Path(bench) / "probe-stability.sh"),
    "candidate_patch_sha256": sha256(Path(bench) / "amplifier.patch"),
    "vref_op_v": vref, "iq_op_a": iq, "loop_gain_1hz_db": loop[0][1],
    "crossover_hz": f1 * (f2 / f1) ** fraction,
    "phase_margin_deg": 180 + p1 + (p2 - p1) * fraction,
    "unity_crossing_bracket_hz_db_deg": crossings[0],
    "vref_pp_80_180ns_v": early, "vref_pp_800_1000ns_v": late,
    "psrr_1hz_small_signal_db": psrr, "overtracking_1hz_delivered": delivered,
    "output_leg_gds_gm": required, "overtracking_1hz_ratio": delivered / required,
}
write_record(record, result)
print(record)
PY
