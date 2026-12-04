# Mirror-load amplifier candidate for DC PSRR

<!-- figure: {"envelope":"envelopes/20261204T111009Z-545c489.json","kind":"count","subset":{},"status":"pass","printed":{"value":"45/45"}} -->
<!-- figure: {"envelope":"envelopes/20261204T111009Z-545c489.json","kind":"extremum","measurement":"psrr_db","extremum":"min","subset":{},"printed":{"value":"63.879","unit":"dB","corner":"wcs/2.970V/125C"}} -->
**The candidate clears > 60 dB DC PSRR at all 45/45 nominal PVT points, but the uncompensated circuit is dynamically unstable and unsuitable for adoption as-is.** On the ratified 45-point DC secant grid (`closed-loop-psrr-cand`, **simulated**, batch fleet), every point passes > 60 dB, with a minimum of **63.879 dB** at `wcs/2.970V/125C` (+8.631 dB over the committed design's 55.248 dB and +3.879 dB above the 60 dB Target, within 1.36 dB of Decision 0015's 65.24 dB infinite-gain ceiling). However, at `wcs/2.970V/125C`, the local small-signal stability probe (`probe-stability.sh`, **simulated**) measures **−69.4°** of phase margin at 44.4 MHz and a growing oscillation on `vref` after a 1 µV supply pulse. The four coarse-step (`tran 2u 2m`) regression grids pass their scalar bounds only because a 2 µs timestep (~90× longer than the ~22.5 ns oscillation period) numerically damps the ~44 MHz oscillation; those passes do not establish stability. The measured proposal and stability/compensation requirements are filed at the circuit's source repository ([2AMLogic/sg13g2-bandgap#875](https://github.com/2AMLogic/sg13g2-bandgap/issues/875)), and conditional local adoption is tracked in [#265](https://github.com/2AMLogic/sg13cmos5l-bandgap/issues/265). [PSRR envelope](envelopes/20261204T111009Z-545c489.json) · [Stability and pulse record](records/20261204T094434Z-f93fe6d.stability.json)

## Circuit delta

The committed first stage loads both PMOS input branches with diode-connected NMOS devices. To raise differential gain, candidate (a′) connects the gate of `XMN2` to `d1`, leaving `XMN1` diode-connected. The earlier mirror-load-only experiment reported reinforcing feedback through the output-biased tail. Candidate (a′) also moves the gate of `XMTAIL` from `out` to a private bias node `nb`, set by an added diode-connected PMOS `XMPB` from `vdd` and a high-resistance poly resistor `XRB` to `vss`. The delta applies only to the staged `bandgap_top` copy inside the six candidate benches (`spec_rows` empty, cited by no manifest item); nothing under `design/`, `layout/`, `spec/` or `manifests/` is modified. [Netlist patch](amplifier.patch) · [Earlier experimental account](https://github.com/2AMLogic/sg13cmos5l-bandgap/issues/168#issuecomment-7053869182)

| Device | Committed W/L | Candidate W/L | Area-relevant change |
|---|---|---|---|
| `XMN1–XMN4` | 10 µm / 1 µm each | 10 µm / 1 µm each | One gate connection changes (`XMN2` gate `d2` → `d1`) |
| `XMTAIL` | 10 µm / 1 µm | 10 µm / 1 µm | Gate moves from `out` to the new bias branch `nb` |
| `XMPB` | — | 5 µm / 1 µm | Adds 5 µm² of drawn gate |
| `XRB` | — | 1 µm / 719 µm | Adds 719 µm² of drawn resistor body |

These are nominal device dimensions; actual cell footprint requires layout, contacts and routing. The branch adds no explicit compensation capacitor. Any stability or settling claim that depends on MoM capacitor corner or mismatch spread is **insufficient-evidence** at this PDK pin.

<!-- figure: {"envelope":"../closed-loop-iq-cand/envelopes/20261204T111356Z-545c489.json","kind":"cell","measurement":"iq_a","corner":"typ/3.300V/27C","printed":{"value":"30.390","unit":"uA"}} -->
<!-- figure: {"envelope":"../closed-loop-iq-cand/envelopes/20261204T111356Z-545c489.json","kind":"extremum","measurement":"iq_a","extremum":"max","subset":{},"printed":{"value":"48.988","unit":"uA","corner":"bcs/3.630V/125C"}} -->
<!-- figure: {"envelope":"../closed-loop-iq-cand/envelopes/20261204T111356Z-545c489.json","kind":"cell","measurement":"iq_a","corner":"wcs/2.970V/125C","printed":{"value":"31.412","unit":"uA"}} -->
**Quiescent-current delta (simulated, `closed-loop-iq-cand` vs `closed-loop-iq`):** the added `XMPB`/`XRB` bias branch raises settled `iq` from 27.946 µA to **30.390 µA** at `typ/3.300V/27C` (+2.444 µA) and from 41.086 µA to **48.988 µA** at `bcs/3.630V/125C` (+7.902 µA, where `res_bcs` lowers `XRB` resistance and `vdd` is highest, leaving only ~1.01 µA of headroom below the 50 µA Target). At `wcs/2.970V/125C`, candidate `iq` is **31.412 µA** (−0.047 µA vs committed 31.459 µA). Across all 45 corners, Δ`iq` spans −0.124 µA to +7.902 µA.

**Composition with `2AMLogic/sg13g2-bandgap` PR #435 (operator-held, untouched):** PR #435 (for `2AMLogic/sg13g2-bandgap#303`) resizes `XMN1–XMN4` from 10 µm / 1 µm to 40 µm / 4 µm against mismatch. That resize preserves nominal `W/L` while increasing device area by 16×, raising output resistance and enlarging nodal capacitances at `d1`/`d2`, which directly shifts the internal first-stage pole and compensation requirement. The `XMN2` gate reconnection can be applied on the resized pair, and both changes should be reconciled once at the source ([2AMLogic/sg13g2-bandgap#875](https://github.com/2AMLogic/sg13g2-bandgap/issues/875)), with loop stability, compensation, mismatch, `iq` and 45-point PSRR verified together. [Source PR #435](https://github.com/2AMLogic/sg13g2-bandgap/pull/435) · [Conditional adoption work](https://github.com/2AMLogic/sg13cmos5l-bandgap/issues/265)

## Single-corner stability and Decision 0015 ceiling verdict

All stability figures below are **simulated, schematic, `wcs/2.970V/125C`**. The stability bench injects AC voltage and current separately at the amplifier output with the loop closed at DC and combines the return ratios as `(Tv × Ti − 1) / (Tv + Ti + 2)`. Simulated return gain is 75.0 dB at 1 Hz with a single unity crossing between 1 Hz and 10 GHz at 44.4 MHz and unwrapped phase −249.4°, giving **−69.4° phase margin**. On the unmodified closed-loop candidate, a 1 µV supply pulse (`tran 0.25n 1u 0 0.25n`) produces 96.8 mV peak-to-peak at `vref` over 80–180 ns and 1.58 V peak-to-peak over 800–1000 ns. This independent check supersedes the positive margin reported in the earlier Builder note. [Probe](probe-stability.sh) · [Simulated record](records/20261204T094434Z-f93fe6d.stability.json)

<!-- figure: {"envelope":"envelopes/20261204T111009Z-545c489.json","kind":"extremum","measurement":"psrr_db","extremum":"min","subset":{},"printed":{"value":"63.879","unit":"dB","corner":"wcs/2.970V/125C"}} -->
<!-- figure: {"envelope":"envelopes/20261204T111009Z-545c489.json","kind":"cell","measurement":"psrr_db","corner":"typ/2.970V/125C","printed":{"value":"64.057","unit":"dB"}} -->
**Plain PSRR verdict and what Decision 0015's ceiling says next:** Yes — candidate (a′) meets > 60 dB at all 45/45 nominal PVT corners on the DC secant grid (worst **63.879 dB** at `wcs/2.970V/125C`, +3.879 dB over Target; **64.057 dB** at `typ/2.970V/125C`). Decision 0015 derived an infinite-gain ceiling of 65.24 dB at `wcs/2.970V/125C` (65.20 dB at `typ/2.970V/125C`) from the `Vds` difference between `XM1` (drain at `sns1`) and `XM3` (drain at `vref`). Candidate (a′) already reaches within 1.36 dB of that ceiling at the worst corner, so an output-leg `Vds`-matching change — candidate (b) — is **not** needed to clear 60 dB nominally (and gain alone can recover at most ~1.36 dB further; moving past ~65.2 dB would require output-leg `Vds` matching). The immediate next step at the source is **frequency compensation** (plus trimming `XRB` or re-biasing the tail to widen the 1.01 µA `iq` margin at `bcs/3.630V/125C`), verified by AC loop gain and fine-step transient before adoption. [Decision 0015](../../spec/decision-records/0015-psrr-dc-attribution.md)

## Seven-row comparison (committed vs candidate)

Every figure below is **simulated, schematic, batch fleet** (PDK `f7bca326…`, 15 staged model files hash-matched, `ngspice-47`). Candidate runs used `klt 0.9.2` against the `0.9.0` fleet runner (`runner_compatibility: "match"`). All seven candidate rows reuse the committed stimuli and measurement limits with `spec_rows: []` (no signoff coverage; item 5 still grades on `sim/closed-loop-psrr/` only). **Caveat on transient rows:** `vref_nominal`, `iq`, `startup_self_starting` and `startup_time` run `tran 2u 2m`; their 2 µs timestep cannot resolve the ~44 MHz oscillation observed in `probe-stability.sh`, so their scalar passes do not certify dynamic stability.

<!-- figure: {"envelope":"../closed-loop-psrr/envelopes/20261113T142833Z-a7d8d30.json","kind":"extremum","measurement":"psrr_db","extremum":"min","subset":{},"anchor":"psrr_dc","printed":{"value":"55.248","unit":"dB","corner":"wcs/2.970V/125C"}} -->
<!-- figure: {"envelope":"envelopes/20261204T111009Z-545c489.json","kind":"count","subset":{},"status":"pass","anchor":"psrr_dc","printed":{"value":"45/45"}} -->
<!-- figure: {"envelope":"envelopes/20261204T111009Z-545c489.json","kind":"extremum","measurement":"psrr_db","extremum":"min","subset":{},"anchor":"psrr_dc","printed":{"value":"63.879","unit":"dB","corner":"wcs/2.970V/125C"}} -->
<!-- figure: {"envelope":"envelopes/20261204T111009Z-545c489.json","kind":"extremum","measurement":"psrr_db","extremum":"max","subset":{},"anchor":"psrr_dc","printed":{"value":"126.959","unit":"dB","corner":"typ/3.630V/27C"}} -->
<!-- figure: {"envelope":"../closed-loop-vref-pvt/envelopes/20261113T143258Z-a7d8d30.json","kind":"cell","measurement":"vref_v","anchor":"vref_nominal","printed":{"value":"1.19696","unit":"V"},"corner":"typ/3.300V/27C"} -->
<!-- figure: {"envelope":"../closed-loop-vref-pvt/envelopes/20261113T143258Z-a7d8d30.json","kind":"extremum","measurement":"vref_settle_v","anchor":"vref_nominal","printed":{"value":"16.04","unit":"nV","corner":"wcs/3.630V/-40C"},"extremum":"max"} -->
<!-- figure: {"envelope":"../closed-loop-vref-pvt-cand/envelopes/20261204T111212Z-545c489.json","kind":"count","subset":{},"status":"pass","anchor":"vref_nominal","printed":{"value":"45/45"}} -->
<!-- figure: {"envelope":"../closed-loop-vref-pvt-cand/envelopes/20261204T111212Z-545c489.json","kind":"cell","measurement":"vref_v","anchor":"vref_nominal","printed":{"value":"1.19856","unit":"V"},"corner":"typ/3.300V/27C"} -->
<!-- figure: {"envelope":"../closed-loop-vref-pvt-cand/envelopes/20261204T111212Z-545c489.json","kind":"extremum","measurement":"vref_settle_v","anchor":"vref_nominal","printed":{"value":"3.408","unit":"uV","corner":"wcs/2.970V/-40C"},"extremum":"max"} -->
<!-- figure: {"envelope":"../closed-loop-vref-pvt-boxtc/envelopes/20261113T142724Z-a7d8d30.json","kind":"extremum","measurement":"tc_endpoint_ppm_per_c","anchor":"tc_endpoint","printed":{"value":"38.759"},"extremum":"max"} -->
<!-- figure: {"envelope":"../closed-loop-vref-pvt-boxtc-cand/envelopes/20261204T111356Z-545c489.json","kind":"count","subset":{},"status":"pass","anchor":"tc_endpoint","printed":{"value":"15/15"}} -->
<!-- figure: {"envelope":"../closed-loop-vref-pvt-boxtc-cand/envelopes/20261204T111356Z-545c489.json","kind":"extremum","measurement":"tc_endpoint_ppm_per_c","anchor":"tc_endpoint","printed":{"value":"23.904"},"extremum":"max"} -->
<!-- figure: {"envelope":"../closed-loop-vref-pvt-boxtc/envelopes/20261113T142724Z-a7d8d30.json","kind":"extremum","measurement":"tc_box_ppm_per_c","anchor":"tc_box","printed":{"value":"39.186"},"extremum":"max"} -->
<!-- figure: {"envelope":"../closed-loop-vref-pvt-boxtc-cand/envelopes/20261204T111356Z-545c489.json","kind":"count","subset":{},"status":"pass","anchor":"tc_box","printed":{"value":"15/15"}} -->
<!-- figure: {"envelope":"../closed-loop-vref-pvt-boxtc-cand/envelopes/20261204T111356Z-545c489.json","kind":"extremum","measurement":"tc_box_ppm_per_c","anchor":"tc_box","printed":{"value":"26.100"},"extremum":"max"} -->
<!-- figure: {"envelope":"../closed-loop-iq/envelopes/20261113T142946Z-a7d8d30.json","kind":"extremum","measurement":"iq_a","extremum":"max","subset":{},"anchor":"closed-loop-iq","printed":{"value":"41.086","unit":"uA","corner":"bcs/3.630V/125C"}} -->
<!-- figure: {"envelope":"../closed-loop-iq-cand/envelopes/20261204T111356Z-545c489.json","kind":"count","subset":{},"status":"pass","anchor":"closed-loop-iq","printed":{"value":"45/45"}} -->
<!-- figure: {"envelope":"../closed-loop-iq-cand/envelopes/20261204T111356Z-545c489.json","kind":"extremum","measurement":"iq_a","extremum":"max","subset":{},"anchor":"closed-loop-iq","printed":{"value":"48.988","unit":"uA","corner":"bcs/3.630V/125C"}} -->
<!-- figure: {"envelope":"../closed-loop-iq-cand/envelopes/20261204T111356Z-545c489.json","kind":"extremum","measurement":"iq_settle_a","extremum":"max","subset":{},"anchor":"closed-loop-iq","printed":{"value":"0.193","unit":"nA","corner":"wcs/2.970V/125C"}} -->
<!-- figure: {"envelope":"../closed-loop-startup/envelopes/20261113T143138Z-a7d8d30.json","kind":"extremum","measurement":"dvsns_v","anchor":"startup_self_starting","printed":{"value":"0.494","unit":"mV","corner":"bcs/2.970V/125C"},"extremum":"max"} -->
<!-- figure: {"envelope":"../closed-loop-startup/envelopes/20261113T143138Z-a7d8d30.json","kind":"extremum","measurement":"det_release_ratio","anchor":"startup_self_starting","printed":{"value":"0.00890","corner":"wcs/3.630V/125C"},"extremum":"max"} -->
<!-- figure: {"envelope":"../closed-loop-startup/envelopes/20261113T143138Z-a7d8d30.json","kind":"extremum","measurement":"fb_headroom_v","anchor":"startup_self_starting","printed":{"value":"0.700","unit":"V","corner":"bcs/3.630V/125C"},"extremum":"min"} -->
<!-- figure: {"envelope":"../closed-loop-startup-cand/envelopes/20261204T111513Z-545c489.json","kind":"count","subset":{},"status":"pass","anchor":"startup_self_starting","printed":{"value":"45/45"}} -->
<!-- figure: {"envelope":"../closed-loop-startup-cand/envelopes/20261204T111513Z-545c489.json","kind":"extremum","measurement":"dvsns_v","anchor":"startup_self_starting","printed":{"value":"0.141","unit":"mV","corner":"wcs/2.970V/125C"},"extremum":"max"} -->
<!-- figure: {"envelope":"../closed-loop-startup-cand/envelopes/20261204T111513Z-545c489.json","kind":"extremum","measurement":"det_release_ratio","anchor":"startup_self_starting","printed":{"value":"0.00888","corner":"wcs/3.630V/125C"},"extremum":"max"} -->
<!-- figure: {"envelope":"../closed-loop-startup-cand/envelopes/20261204T111513Z-545c489.json","kind":"extremum","measurement":"fb_headroom_v","anchor":"startup_self_starting","printed":{"value":"0.701","unit":"V","corner":"bcs/3.630V/125C"},"extremum":"min"} -->
<!-- figure: {"envelope":"../closed-loop-startup-cand/envelopes/20261204T111513Z-545c489.json","kind":"count","subset":{},"status":"pass","anchor":"startup_time","printed":{"value":"45/45"}} -->
| Row and committed bench | Target or bench criterion | Committed simulated result and binding corner | Candidate (a′) simulated result and binding corner |
|---|---|---|---|
| `psrr_dc` · `closed-loop-psrr` | >60 dB at every point | Fail, 21/45 pass. Minimum 55.248 dB at `wcs/2.970V/125C` | **Pass, 45/45 pass** (`closed-loop-psrr-cand`). Minimum **63.879 dB** at `wcs/2.970V/125C`; max 126.959 dB at `typ/3.630V/27C` (unstable at 44.4 MHz — see above) |
| `vref_nominal` · `closed-loop-vref-pvt` | TC-null reference, settle error <1 mV | Pass, 1.19696 V at `typ/3.300V/27C`. Maximum settle error 16.04 nV at `wcs/3.630V/-40C` | Pass, 45/45 (`closed-loop-vref-pvt-cand`, 2 µs tran). 1.19856 V at `typ/3.300V/27C`. Maximum settle error 3.408 µV at `wcs/2.970V/-40C` |
| `tc_endpoint` · `closed-loop-vref-pvt-boxtc` | <50 ppm/°C (15 sweeps × 166 temps) | Pass, maximum 38.759 ppm/°C at `bcs/3.630V` over −40 to 125 °C | Pass, 15/15 (`closed-loop-vref-pvt-boxtc-cand`, 166 temps each). Maximum **23.904 ppm/°C** at `bcs/2.970V` over −40 to 125 °C |
| `tc_box` · `closed-loop-vref-pvt-boxtc` | <50 ppm/°C (15 sweeps × 166 temps) | Pass, maximum 39.186 ppm/°C at `bcs/3.630V` over −40 to 125 °C | Pass, 15/15 (`closed-loop-vref-pvt-boxtc-cand`, 166 temps each). Maximum **26.100 ppm/°C** at `bcs/2.970V` over −40 to 125 °C |
| `iq` · `closed-loop-iq` | Settled Iq <50 µA, final-window excursion <1 µA | Pass, maximum 41.086 µA at `bcs/3.630V/125C`. Maximum excursion 0.983 pA at `sf/3.630V/-40C` | Pass, 45/45 (`closed-loop-iq-cand`, 2 µs tran). Maximum **48.988 µA** at `bcs/3.630V/125C` (+7.902 µA, ~1.01 µA margin). Maximum excursion 0.193 nA at `wcs/2.970V/125C` |
| `startup_self_starting` · `closed-loop-startup` | Release ≤0.2, sense error ≤20 mV, feedback headroom ≥0.05 V | Pass. Maximum release ratio 0.00890 at `wcs/3.630V/125C`, maximum error 0.494 mV at `bcs/2.970V/125C`, minimum headroom 0.700 V at `bcs/3.630V/125C` | Pass, 45/45 (`closed-loop-startup-cand`, 2 µs tran). Maximum release ratio 0.00888 at `wcs/3.630V/125C`, maximum error 0.141 mV at `wcs/2.970V/125C`, minimum headroom 0.701 V at `bcs/3.630V/125C` |
| `startup_time` · `closed-loop-startup` | <1 ms after power-up | Pass, maximum 100 µs at `wcs/2.970V/-40C` | Pass, 45/45 (`closed-loop-startup-cand`, 2 µs tran). Maximum 102 µs at `wcs/2.970V/-40C` |

## 12-point OP over-tracking comparison (`closed-loop-psrr-cand-op` vs `closed-loop-psrr-op`)

<!-- figure: {"envelope":"../closed-loop-psrr-cand-op/envelopes/20261204T111211Z-545c489.json","kind":"count","subset":{},"status":"pass","printed":{"value":"12/12"}} -->
<!-- figure: {"envelope":"../closed-loop-psrr-cand-op/envelopes/20261204T111211Z-545c489.json","kind":"range","measurement":"overtracking_ratio","subset":{},"printed":{"min":"0.885","max":"1.084"}} -->
All 12/12 points of `closed-loop-psrr-cand-op` (**simulated**, batch fleet) returned finite values with zero diagnostics and reproduce `closed-loop-psrr-cand`'s `psrr_db` to `0.00e+00 dB` across all 12 shared corners. Raising the amplifier's DC gain moves the delivered/required over-tracking ratio (`(dFb/dVdd − 1) / (gds_M3/gm_M3)`) from 0.640–1.159 (committed, `closed-loop-psrr-op`) to **0.885–1.084** (candidate), pinning delivered over-tracking closely onto the input leg's `gds(XM1)/gm(XM1)` across every corner. That directly confirms Decision 0015's mechanism: the remaining ~11% deficit at `wcs/2.970V/125C` (0.886 vs 1.000) is set by `gds(XM1)/gm(XM1) / (gds(XM3)/gm(XM3)) = 0.890`, the topology's own `Vds`-mismatch ceiling. [Committed attribution](../closed-loop-psrr-op/README.md) · [Candidate OP envelope](../closed-loop-psrr-cand-op/envelopes/20261204T111211Z-545c489.json)

<!-- figure: {"envelope":"../closed-loop-psrr-cand-op/envelopes/20261204T111211Z-545c489.json","kind":"cell","measurement":"psrr_db","corner":"typ/2.970V/27C","anchor":"typ/2.970V/27C","printed":{"value":"67.423"}} -->
<!-- figure: {"envelope":"../closed-loop-psrr-cand-op/envelopes/20261204T111211Z-545c489.json","kind":"cell","measurement":"overtracking_ratio","corner":"typ/2.970V/27C","anchor":"typ/2.970V/27C","printed":{"value":"0.920"}} -->
<!-- figure: {"envelope":"../closed-loop-psrr-cand-op/envelopes/20261204T111211Z-545c489.json","kind":"cell","measurement":"psrr_db","corner":"typ/2.970V/125C","anchor":"typ/2.970V/125C","printed":{"value":"64.057"}} -->
<!-- figure: {"envelope":"../closed-loop-psrr-cand-op/envelopes/20261204T111211Z-545c489.json","kind":"cell","measurement":"overtracking_ratio","corner":"typ/2.970V/125C","anchor":"typ/2.970V/125C","printed":{"value":"0.885"}} -->
<!-- figure: {"envelope":"../closed-loop-psrr-cand-op/envelopes/20261204T111211Z-545c489.json","kind":"cell","measurement":"psrr_db","corner":"typ/3.300V/27C","anchor":"typ/3.300V/27C","printed":{"value":"71.194"}} -->
<!-- figure: {"envelope":"../closed-loop-psrr-cand-op/envelopes/20261204T111211Z-545c489.json","kind":"cell","measurement":"overtracking_ratio","corner":"typ/3.300V/27C","anchor":"typ/3.300V/27C","printed":{"value":"0.953"}} -->
<!-- figure: {"envelope":"../closed-loop-psrr-cand-op/envelopes/20261204T111211Z-545c489.json","kind":"cell","measurement":"psrr_db","corner":"typ/3.300V/125C","anchor":"typ/3.300V/125C","printed":{"value":"69.045"}} -->
<!-- figure: {"envelope":"../closed-loop-psrr-cand-op/envelopes/20261204T111211Z-545c489.json","kind":"cell","measurement":"overtracking_ratio","corner":"typ/3.300V/125C","anchor":"typ/3.300V/125C","printed":{"value":"0.940"}} -->
<!-- figure: {"envelope":"../closed-loop-psrr-cand-op/envelopes/20261204T111211Z-545c489.json","kind":"cell","measurement":"psrr_db","corner":"typ/3.630V/27C","anchor":"typ/3.630V/27C","printed":{"value":"126.959"}} -->
<!-- figure: {"envelope":"../closed-loop-psrr-cand-op/envelopes/20261204T111211Z-545c489.json","kind":"cell","measurement":"overtracking_ratio","corner":"typ/3.630V/27C","anchor":"typ/3.630V/27C","printed":{"value":"1.024"}} -->
<!-- figure: {"envelope":"../closed-loop-psrr-cand-op/envelopes/20261204T111211Z-545c489.json","kind":"cell","measurement":"psrr_db","corner":"typ/3.630V/125C","anchor":"typ/3.630V/125C","printed":{"value":"72.960"}} -->
<!-- figure: {"envelope":"../closed-loop-psrr-cand-op/envelopes/20261204T111211Z-545c489.json","kind":"cell","measurement":"overtracking_ratio","corner":"typ/3.630V/125C","anchor":"typ/3.630V/125C","printed":{"value":"1.078"}} -->
<!-- figure: {"envelope":"../closed-loop-psrr-cand-op/envelopes/20261204T111211Z-545c489.json","kind":"cell","measurement":"psrr_db","corner":"wcs/2.970V/27C","anchor":"wcs/2.970V/27C","printed":{"value":"67.001"}} -->
<!-- figure: {"envelope":"../closed-loop-psrr-cand-op/envelopes/20261204T111211Z-545c489.json","kind":"cell","measurement":"overtracking_ratio","corner":"wcs/2.970V/27C","anchor":"wcs/2.970V/27C","printed":{"value":"0.918"}} -->
<!-- figure: {"envelope":"../closed-loop-psrr-cand-op/envelopes/20261204T111211Z-545c489.json","kind":"cell","measurement":"psrr_db","corner":"wcs/2.970V/125C","anchor":"wcs/2.970V/125C","printed":{"value":"63.879"}} -->
<!-- figure: {"envelope":"../closed-loop-psrr-cand-op/envelopes/20261204T111211Z-545c489.json","kind":"cell","measurement":"overtracking_ratio","corner":"wcs/2.970V/125C","anchor":"wcs/2.970V/125C","printed":{"value":"0.886"}} -->
<!-- figure: {"envelope":"../closed-loop-psrr-cand-op/envelopes/20261204T111211Z-545c489.json","kind":"cell","measurement":"psrr_db","corner":"wcs/3.300V/27C","anchor":"wcs/3.300V/27C","printed":{"value":"70.782"}} -->
<!-- figure: {"envelope":"../closed-loop-psrr-cand-op/envelopes/20261204T111211Z-545c489.json","kind":"cell","measurement":"overtracking_ratio","corner":"wcs/3.300V/27C","anchor":"wcs/3.300V/27C","printed":{"value":"0.953"}} -->
<!-- figure: {"envelope":"../closed-loop-psrr-cand-op/envelopes/20261204T111211Z-545c489.json","kind":"cell","measurement":"psrr_db","corner":"wcs/3.300V/125C","anchor":"wcs/3.300V/125C","printed":{"value":"68.929"}} -->
<!-- figure: {"envelope":"../closed-loop-psrr-cand-op/envelopes/20261204T111211Z-545c489.json","kind":"cell","measurement":"overtracking_ratio","corner":"wcs/3.300V/125C","anchor":"wcs/3.300V/125C","printed":{"value":"0.942"}} -->
<!-- figure: {"envelope":"../closed-loop-psrr-cand-op/envelopes/20261204T111211Z-545c489.json","kind":"cell","measurement":"psrr_db","corner":"wcs/3.630V/27C","anchor":"wcs/3.630V/27C","printed":{"value":"112.725"}} -->
<!-- figure: {"envelope":"../closed-loop-psrr-cand-op/envelopes/20261204T111211Z-545c489.json","kind":"cell","measurement":"overtracking_ratio","corner":"wcs/3.630V/27C","anchor":"wcs/3.630V/27C","printed":{"value":"1.026"}} -->
<!-- figure: {"envelope":"../closed-loop-psrr-cand-op/envelopes/20261204T111211Z-545c489.json","kind":"cell","measurement":"psrr_db","corner":"wcs/3.630V/125C","anchor":"wcs/3.630V/125C","printed":{"value":"72.428"}} -->
<!-- figure: {"envelope":"../closed-loop-psrr-cand-op/envelopes/20261204T111211Z-545c489.json","kind":"cell","measurement":"overtracking_ratio","corner":"wcs/3.630V/125C","anchor":"wcs/3.630V/125C","printed":{"value":"1.083"}} -->
| Corner | Committed PSRR (dB) | Candidate PSRR (dB) | Committed del/req | Candidate delivered (ppm) | Candidate required `gds/gm` M3 (ppm) | Candidate del/req | Input leg `gds/gm` M1 (ppm) |
|---|---:|---:|---:|---:|---:|---:|---:|
| `typ/2.970V/27C` | 56.240 | 67.423 | 0.649 | 903.68 | 982.74 | 0.920 | 908.55 |
| `typ/2.970V/125C` | 55.741 | 64.057 | 0.667 | 993.85 | 1122.63 | 0.885 | 996.18 |
| `typ/3.300V/27C` | 59.443 | 71.194 | 0.749 | 877.29 | 920.86 | 0.953 | 877.03 |
| `typ/3.300V/125C` | 62.743 | 69.045 | 0.851 | 973.83 | 1036.46 | 0.940 | 971.14 |
| `typ/3.630V/27C` | 66.795 | 126.959 | 0.902 | 903.44 | 881.83 | 1.024 | 899.59 |
| `typ/3.630V/125C` | 65.164 | 72.960 | 1.159 | 1058.35 | 981.48 | 1.078 | 1051.67 |
| `wcs/2.970V/27C` | 55.858 | 67.001 | 0.640 | 893.76 | 973.63 | 0.918 | 901.58 |
| **`wcs/2.970V/125C`** | **55.248** | **63.879** | **0.652** | **982.98** | **1109.54** | **0.886** | **987.00** |
| `wcs/3.300V/27C` | 58.816 | 70.782 | 0.735 | 870.21 | 913.55 | 0.953 | 871.40 |
| `wcs/3.300V/125C` | 61.367 | 68.929 | 0.827 | 966.11 | 1026.00 | 0.942 | 963.85 |
| `wcs/3.630V/27C` | 65.497 | 112.725 | 0.887 | 899.01 | 875.87 | 1.026 | 895.36 |
| `wcs/3.630V/125C` | 67.470 | 72.428 | 1.128 | 1054.04 | 972.94 | 1.083 | 1046.54 |

## Batch evidence index (2026-12-04, SIMULATED)

| Bench | Units | Batch job ID | Envelope | Record |
|---|---:|---|---|---|
| `closed-loop-psrr-cand` | 45/45 | `klt-sim-5d0bfb94b742` | [20261204T111009Z-545c489.json](envelopes/20261204T111009Z-545c489.json) | [20261204T111009Z-545c489.json](records/20261204T111009Z-545c489.json) |
| `closed-loop-psrr-cand-op` | 12/12 | `klt-sim-45ef2894c88a` | [20261204T111211Z-545c489.json](../closed-loop-psrr-cand-op/envelopes/20261204T111211Z-545c489.json) | [20261204T111211Z-545c489.json](../closed-loop-psrr-cand-op/records/20261204T111211Z-545c489.json) |
| `closed-loop-vref-pvt-cand` | 45/45 | `klt-sim-9c7eaa2ca497` | [20261204T111212Z-545c489.json](../closed-loop-vref-pvt-cand/envelopes/20261204T111212Z-545c489.json) | [20261204T111212Z-545c489.json](../closed-loop-vref-pvt-cand/records/20261204T111212Z-545c489.json) |
| `closed-loop-vref-pvt-boxtc-cand` | 15/15 (×166 temps) | `klt-sim-12d9b8f884d0` | [20261204T111356Z-545c489.json](../closed-loop-vref-pvt-boxtc-cand/envelopes/20261204T111356Z-545c489.json) | [20261204T111356Z-545c489.json](../closed-loop-vref-pvt-boxtc-cand/records/20261204T111356Z-545c489.json) |
| `closed-loop-iq-cand` | 45/45 | `klt-sim-1473936c4818` | [20261204T111356Z-545c489.json](../closed-loop-iq-cand/envelopes/20261204T111356Z-545c489.json) | [20261204T111356Z-545c489.json](../closed-loop-iq-cand/records/20261204T111356Z-545c489.json) |
| `closed-loop-startup-cand` | 45/45 | `klt-sim-782d8fe03a8b` | [20261204T111513Z-545c489.json](../closed-loop-startup-cand/envelopes/20261204T111513Z-545c489.json) | [20261204T111513Z-545c489.json](../closed-loop-startup-cand/records/20261204T111513Z-545c489.json) |

## Reproduction

Run the fixed-corner probe with `sim/closed-loop-psrr-cand/probe-stability.sh`. For the six submissions, use a worker holding `batch-runner-submit`, the pinned simulation environment, and a `klt` client matching the fleet runner's minor release (`0.9.x`, e.g., `uvx --from "klayout-tools==0.9.*" klt` when the host carries a newer minor). Run each command independently so an observed bound failure is recorded and the other benches still run.

```sh
source sim/env.sh
sim/grid-run.sh closed-loop-psrr-cand
sim/grid-run.sh closed-loop-vref-pvt-cand
sim/grid-run.sh closed-loop-vref-pvt-boxtc-cand
sim/grid-run.sh closed-loop-iq-cand
sim/grid-run.sh closed-loop-startup-cand
sim/grid-run.sh closed-loop-psrr-cand-op
```

PSRR, Vref, Iq and startup each expand to 45 operating points. Both temperature coefficients use the ratified 15 process/supply units with 166 temperatures per unit, covering all three grid temperatures. The attribution request repeats the 12-point OP sub-grid and measures the same finite rail step on the candidate. Each bench records an empty `spec_rows` list. Item 5 continues to cite the committed PSRR grid.
