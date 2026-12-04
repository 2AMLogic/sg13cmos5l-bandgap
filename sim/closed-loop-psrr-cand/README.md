# Mirror-load amplifier candidate for DC PSRR

**The uncompensated candidate is unstable at the committed design’s binding PSRR corner.** At `wcs/2.970V/125C`, the candidate stability bench simulated **63.88 dB** of small-signal supply rejection at 1 Hz and **−69.4°** of phase margin. A pulse on the supply produced a growing oscillation on the reference output. Whether the candidate exceeds 60 dB on the ratified 45-point DC secant grid is **undetermined**. The batch submission stopped before uploading the netlist because the worker lacked the `batch-runner-submit` profile. [Stability and pulse record](records/20261204T094434Z-f93fe6d.stability.json) · [Batch submission record](records/20261204T094050Z-f85e977.json)

## Circuit delta

The committed first stage loads both PMOS input branches with diode-connected NMOS devices. To raise differential gain, connect the gate of `XMN2` to `d1`, leaving `XMN1` diode-connected. The earlier mirror-load-only experiment reported reinforcing feedback through the output-biased tail. The reconstructed candidate (a′) also moves the gate of `XMTAIL` from `out` to a private bias node `nb`. A diode-connected PMOS `XMPB` from the supply and a high-resistance poly resistor `XRB` to ground set that voltage. The delta applies to the amplifier inside the staged `bandgap_top` export. [Netlist patch](amplifier.patch) · [Earlier experimental account](https://github.com/2AMLogic/sg13cmos5l-bandgap/issues/168#issuecomment-7053869182)

| Device | Committed W/L | Candidate W/L | Area-relevant change |
|---|---|---|---|
| `XMN1–XMN4` | 10 µm / 1 µm each | 10 µm / 1 µm each | One gate connection changes |
| `XMTAIL` | 10 µm / 1 µm | 10 µm / 1 µm | Gate moves to the new bias branch |
| `XMPB` | — | 5 µm / 1 µm | Adds 5 µm² of drawn gate |
| `XRB` | — | 1 µm / 719 µm | Adds 719 µm² of drawn resistor body |

These are nominal device dimensions. Cell footprint requires layout, contacts and routing. The branch adds no explicit compensation capacitor. Any stability or settling claim that requires MoM capacitor spread is **insufficient-evidence** at this PDK pin.

The source project’s proposed mismatch resize changes `XMN1–XMN4` to 40 µm / 4 µm. It preserves nominal W/L but changes device area, output conductance and capacitances. The gate reconnection can be drawn on the resized pair. Its loop stability, branch bias, mismatch and PSRR would need to be measured together on that source design. [Source PR #435](https://github.com/2AMLogic/sg13g2-bandgap/pull/435) · [Conditional adoption work](https://github.com/2AMLogic/sg13cmos5l-bandgap/issues/265)

## Single-corner stability and mechanism

All results in this section are **simulated, schematic, wcs / 2.970 V / 125 °C**. The stability bench injects AC voltage and current separately at the amplifier output with the loop closed at DC. It combines the voltage and current return ratios as `(Tv × Ti − 1) / (Tv + Ti + 2)`. The simulated return gain was 75.0 dB at 1 Hz. The only unity crossing between 1 Hz and 10 GHz was at 44.4 MHz. Unwrapped phase there was −249.4°, giving the negative phase margin above. On the original closed-loop candidate, a 1 µV supply pulse produced 96.8 mV peak-to-peak at Vref over 80–180 ns and 1.58 V over 800–1000 ns. This independent check contradicts the positive margin reported in the earlier Builder note. [Probe](probe-stability.sh) · [Simulated record](records/20261204T094434Z-f93fe6d.stability.json)

At the same corner, the committed DC attribution bench found a delivered/required over-tracking ratio of 0.652 across its ±50 mV rail excursion. In the candidate probe the linearized 1 Hz excess tracking was 982.85 µV/V and the output mirror’s operating-point `gds/gm` was 1109.54 µV/V, giving 0.886. The candidate’s operating-point supply current was 31.412 µA. The committed Iq transient settled at 31.459 µA at this corner. The −0.047 µA difference compares a DC solution with a settled transient. Candidate settled Iq still requires the regression grid. [Committed attribution](../closed-loop-psrr-op/README.md) · [Candidate probe](records/20261204T094434Z-f93fe6d.stability.json) · [Committed Iq envelope](../closed-loop-iq/envelopes/20261113T142946Z-a7d8d30.json)

Decision 0015 derives a 65.24 dB infinite-gain ceiling at this corner from the difference in input- and output-mirror drain voltages. It is a model estimate for the committed geometry. A compensation change needs to produce a stable bias trajectory before the candidate’s DC margin can guide a decision about output-leg Vds matching. [Decision 0015](../../spec/decision-records/0015-psrr-dc-attribution.md)

## Row comparison

Every committed figure below is **simulated** on the named item-5 batch bench. Each candidate row uses the same stimulus and measurement limits. Candidate batch coverage is zero for every row. The operating-point and 1 Hz measurements above cannot grade these rows.

<!-- figure: {"envelope":"../closed-loop-psrr/envelopes/20261113T142833Z-a7d8d30.json","kind":"extremum","measurement":"psrr_db","extremum":"min","subset":{},"anchor":"psrr_dc","printed":{"value":"55.248","unit":"dB","corner":"wcs/2.970V/125C"}} -->
<!-- figure: {"envelope":"../closed-loop-iq/envelopes/20261113T142946Z-a7d8d30.json","kind":"extremum","measurement":"iq_a","extremum":"max","subset":{},"anchor":"closed-loop-iq","printed":{"value":"41.086","unit":"uA","corner":"bcs/3.630V/125C"}} -->
<!-- figure: {"envelope":"../closed-loop-vref-pvt/envelopes/20261113T143258Z-a7d8d30.json","kind":"cell","measurement":"vref_v","anchor":"vref_nominal","printed":{"value":"1.19696","unit":"V"},"corner":"typ/3.300V/27C"} -->
<!-- figure: {"envelope":"../closed-loop-vref-pvt/envelopes/20261113T143258Z-a7d8d30.json","kind":"extremum","measurement":"vref_settle_v","anchor":"vref_nominal","printed":{"value":"16.04","unit":"nV","corner":"wcs/3.630V/-40C"},"extremum":"max"} -->
<!-- figure: {"envelope":"../closed-loop-vref-pvt-boxtc/envelopes/20261113T142724Z-a7d8d30.json","kind":"extremum","measurement":"tc_endpoint_ppm_per_c","anchor":"tc_endpoint","printed":{"value":"38.759"},"extremum":"max"} -->
<!-- figure: {"envelope":"../closed-loop-vref-pvt-boxtc/envelopes/20261113T142724Z-a7d8d30.json","kind":"extremum","measurement":"tc_box_ppm_per_c","anchor":"tc_box","printed":{"value":"39.186"},"extremum":"max"} -->
<!-- figure: {"envelope":"../closed-loop-startup/envelopes/20261113T143138Z-a7d8d30.json","kind":"extremum","measurement":"dvsns_v","anchor":"startup_self_starting","printed":{"value":"0.494","unit":"mV","corner":"bcs/2.970V/125C"},"extremum":"max"} -->
<!-- figure: {"envelope":"../closed-loop-startup/envelopes/20261113T143138Z-a7d8d30.json","kind":"extremum","measurement":"det_release_ratio","anchor":"startup_self_starting","printed":{"value":"0.00890","corner":"wcs/3.630V/125C"},"extremum":"max"} -->
<!-- figure: {"envelope":"../closed-loop-startup/envelopes/20261113T143138Z-a7d8d30.json","kind":"extremum","measurement":"fb_headroom_v","anchor":"startup_self_starting","printed":{"value":"0.700","unit":"V","corner":"bcs/3.630V/125C"},"extremum":"min"} -->
| Row and committed bench | Target or bench criterion | Committed simulated result and binding corner | Candidate grid |
|---|---|---|---|
| `psrr_dc` · `closed-loop-psrr` | >60 dB at every point | Fail, 21/45 pass. Minimum 55.248 dB at `wcs/2.970V/125C` | Unmeasured |
| `vref_nominal` · `closed-loop-vref-pvt` | TC-null reference, settle error <1 mV | Pass, 1.19696 V at `typ/3.300V/27C`. Maximum settle error 16.04 nV at `wcs/3.630V/-40C` | Unmeasured |
| `tc_endpoint` · `closed-loop-vref-pvt-boxtc` | <50 ppm/°C | Pass, maximum 38.759 ppm/°C at `bcs/3.630V` over −40 to 125 °C | Unmeasured |
| `tc_box` · `closed-loop-vref-pvt-boxtc` | <50 ppm/°C | Pass, maximum 39.186 ppm/°C at `bcs/3.630V` over −40 to 125 °C | Unmeasured |
| `iq` · `closed-loop-iq` | Settled Iq <50 µA, final-window excursion <1 µA | Pass, maximum 41.086 µA at `bcs/3.630V/125C`. Maximum excursion 0.983 pA at `sf/3.630V/-40C` | Unmeasured |
| `startup_self_starting` · `closed-loop-startup` | Release ≤0.2, sense error ≤20 mV, feedback headroom ≥0.05 V | Pass. Maximum release ratio 0.00890 at `wcs/3.630V/125C`, maximum error 0.494 mV at `bcs/2.970V/125C`, minimum headroom 0.700 V at `bcs/3.630V/125C` | Unmeasured |
| `startup_time` · `closed-loop-startup` | <1 ms after power-up | Pass, maximum 100 µs at `wcs/2.970V/-40C` | Unmeasured |

## Reproduction

Run the fixed-corner probe with `sim/closed-loop-psrr-cand/probe-stability.sh`. For the six submissions, use a worker holding `batch-runner-submit` and the pinned simulation environment. Run each command independently so an observed bound failure is recorded and the other benches still run.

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
