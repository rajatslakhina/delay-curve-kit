# DelayCurveKit

A delay curve with no family behind it, and a hard right edge.

`DelayShapeKit` asks which of four families your return delays came from, and declines when none of
them fits. That refusal is correct and it is also the end of the road: a correction that needs a
survival curve gets nothing back. `DelayCurveKit` asks nothing. It estimates the survival function
directly from the labels that came back and the requests still waiting — and then refuses to say
anything at all about times past the last thing anybody observed.

The trade is the whole point. A fitted family is a formula, so it answers at every time, including
the times where nothing was ever observed and nothing could have contradicted it. A product-limit
estimate ends where the steps end. Neither is the safer default in general. Only one of them tells
you which of its numbers you paid for.

```swift
let sample = try CurveSample(observations)
let report = CurveReport.make(for: sample)

report.curve?.survival(at: 12)   // 0.1153
report.curve?.survival(at: 30)   // nil — past the last observation
```

## Screenshots

![architecture](Screenshots/architecture.svg)
![demo output](Screenshots/demo-output.svg)
![gates](Screenshots/gates.svg)

## Install

```swift
.package(url: "https://github.com/rajatslakhina/delay-curve-kit.git", from: "1.0.0")
```

Products: `DelayCurveKit` (the estimator), `DelayCurveShape` (holds a fitted
[`DelayShapeKit`](https://github.com/rajatslakhina/delay-shape-kit) family against the empirical
curve), `DelayCurveDemo` (a runnable end-to-end demo).

## What it does

| Type | Question it answers |
|---|---|
| `CurveObservation` | did this label come back, or is the request still waiting? |
| `CurveSample` | the panel, validated once — support limit, whether it ends with an event |
| `KaplanMeier` | the product-limit estimate, with Greenwood variance and a log(-log) band |
| `SurvivalCurve` | the step function, and `survival(at:)` returning `nil` past its support |
| `RestrictedMean` | area under the curve over a **stated** window, refusing one that runs past the data |
| `CurveComparison` | two classes compared over a shared window |
| `HorizonSweep` | the same comparison at *every* horizon, because one horizon can cancel |
| `LogRank` | the standard test, computed and reported — see below for why it is not used to decide |
| `CurveEstimator` | an actor that caches reports, bounded and oldest-first |

## Three decisions worth knowing about

**The estimator does not extrapolate, and that is enforced rather than recommended.**
`survival(at:)` returns `Double?`. Past the support limit it returns `0` if every request reported
and **`nil` otherwise**, because a curve that stopped at 0.1153 has its remaining mass at some time
the data does not contain. `RestrictedMean.over(_:horizon:)` throws on a horizon past the support
instead of clamping to one it can reach — clamping would return a number computed over a window the
caller did not ask for, under a name suggesting they did. The survival literature's standing advice
is to place the horizon at or before the last observed event precisely to avoid extrapolating; this
package makes that a type error rather than a guideline.

**The confidence band is built on the log(-log) scale, and thin points are marked rather than
deleted.** A linear band `S ± z·SE` reaches above 1 near the top of the curve and below 0 near the
bottom, which are not possible values for a share still outstanding. Transforming, building a
symmetric interval, and transforming back keeps the band inside `(0, 1)` by construction — no
clamping, so no squashed interval pretending to be a measured one. Separately, Greenwood's variance
is known to understate the true variance in the tails where the risk set has thinned, so every point
carries `bandReliable` and every restricted mean inherits it. The tail is flagged, not removed: a
curve with its tail quietly cut off looks more certain than one that admits where it thinned.

**The log-rank test is computed and is not used to decide.** It applies uniform weights across event
times and is only asymptotically optimal under proportional hazards — despite a widespread belief
that it is assumption-free, it assumes at least as much as the Cox model. When two hazards cross,
an early deficit and a late surplus cancel and it reports agreement between curves that agree
nowhere. That is not hypothetical here: the run before this one watched this ecosystem's two label
classes cross at fourteen ticks. In the demo's part D the log-rank returns **p 0.1514** on two
classes the restricted-mean difference separates at **p 0.0000**.

## The demo, and the number that went the other way

`swift run DelayCurveDemo` — 152 lines, reproducible byte-for-byte.

**Part A is the control**, and it is why the rest can be believed. With nothing censored the
product-limit factors telescope into the counting fraction, so the curve must reproduce the
empirical survival function. It does, to `0.000000` at every one of 38 ticks. It does *not* agree to
the last bit — a running product and a single division round differently, and this fixture disagrees
at 1 ulp on nine ticks. The test asserts twelve places, because asserting equality was a claim about
the arithmetic dressed up as a claim about the algebra.

**Part B is the sample `DelayShapeKit` correctly declined** — a mixture of two shifted exponentials,
which none of its four families covers. It returns `no adequate shape`. The curve estimates 25 steps
and tracks the truth to within `0.025` everywhere, while the best-ranked family is off by `0.092` at
t14. Max gap between family and curve: **0.1476 at t12**.

**Part C reads the same population fourteen ticks earlier**, where 263 of 400 requests have not
reported. The curve stops at **0.1153** and returns `nil` from t21 onward. The family answers **10
of the 15 ticks alone**. Asked for a restricted mean over `[0, 30]`, the curve refuses; over
`[0, 20]` it returns `9.4930`, marked thin.

**Part D was written to show the log-rank test failing, and it does — but the replacement failed the
same way first, which is why `HorizonSweep` exists.** The reasoning going in was that a difference in
restricted means would survive where a signed sum cancels. Half right: a restricted mean is *also* a
single number, and area under two crossing curves is also a positive region added to a negative one.
Across six fixtures it never actually cancelled, and the honest reason is a fact about censoring
rather than a property of the statistic — the shared window closes at the earlier of the two
supports, long before the areas can equalise. So the type asks at every horizon, and
`cancelsAtWidestHorizon` reports whether the widest window is hiding a separation a narrower one
shows. **On the demo's data that flag is `false`, and it is printed anyway**, because a guard that
only ever appears when it trips is indistinguishable from a guard that was never wired up.
`HorizonSweepTests` builds the balanced crossing by hand — two classes enclosing an area of exactly
`10.5` over `[0, 20]` and differing by `0.5` over `[0, 5]` — to prove the flag fires when the
situation occurs.

**Part E** shows the risk set thinning from 60 to 1 and the last two points marked `thin`.

## Quality gates

All tool-verified on this machine, Swift 6.2.4:

| Gate | Result |
|---|---|
| `swift build` | 0 warnings, 0 errors |
| `swift test` | **76 tests in 20 suites, 0 failures** |
| `llvm-cov report` | **100.00% regions, functions and lines** across all 17 library files |
| `swiftlint lint --strict` | **0 violations in 27 files** (0.63.2, real binary) |

When the demo's boundary function crossed the 50-line limit and the crossing scenario followed it,
the tables moved into their own methods rather than the limit moving.

## Interoperating

No compile-time dependency on `ProviderGatewayKit`, matching every sibling kit. `DelayCurveShape` is
the one bridge, and it holds a `DelayShapeKit` family against the empirical curve rather than
converting between the two packages' samples — `CurveSample` deliberately does not carry the
per-observation observation limit that a truncated likelihood needs, and inventing one to make a
conversion typecheck would be a fabrication with a cast around it.

## License

MIT.
