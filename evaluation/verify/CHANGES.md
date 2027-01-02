# NepType accuracy check

Engine dictionary `77fb2c90cd99`, 101,346 cases.

| Set | Mode | Cases | First choice before | First choice now | Top 5 now | Fixed | Broken | Fell out of top 5 |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| nepalipi-words | mixed | 4,092 | 61.3% | 61.4% | 90.1% | 1 | **0** | 0 |
| nepalipi-words | all-nepali | 4,092 | 70.9% | 71.0% | 91.3% | 1 | **0** | 0 |
| english-kept | mixed | 40,196 | 99.9% | 99.9% | 100.0% | 0 | **0** | 0 |
| english-in-nepali | all-nepali | 42,356 | 93.5% | 93.5% | 99.8% | 1 | **0** | 0 |
| realtext | mixed | 2,736 | 97.3% | 97.3% | 99.6% | 0 | **0** | 0 |
| realtext | all-nepali | 2,736 | 97.0% | 97.0% | 99.3% | 0 | **0** | 0 |
| nepalipi-sentences | mixed | 2,569 | 70.1% | 70.1% | 74.9% | 1 | **0** | 0 |
| nepalipi-sentences | all-nepali | 2,569 | 71.4% | 71.4% | 74.9% | 1 | **0** | 0 |

## Intended baseline change

| Set | Typed | First choice now | Previous first choice |
|---|---|---|---|
| english-in-nepali\|all-nepali | `jai` | जय | हाइ |

`jai` now gives जय first, as the maintainer set on this branch. हाइ stays second, so the stored code moved from 1 to 2.

## Fixed (5)

| Set | Typed | First choice now | Expected |
|---|---|---|---|
| nepalipi-words\|mixed | `dinai` | दिनै | दिनै |
| nepalipi-words\|all-nepali | `dinai` | दिनै | दिनै |
| english-in-nepali\|all-nepali | `carte` | कर्ट | कर्ट |
| nepalipi-sentences\|mixed | `long-081#20` | दिनै | दिनै |
| nepalipi-sentences\|all-nepali | `long-081#20` | दिनै | दिनै |
