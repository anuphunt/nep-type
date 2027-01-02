# NepType accuracy check

Engine dictionary `50051e166812`, 101,366 cases in 47 s.

| Set | Mode | Cases | First choice before | First choice now | Top 5 now | Fixed | Broken | Fell out of top 5 |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| nepalipi-words | mixed | 4,092 | 61.3% | 61.3% | 90.1% | 0 | **0** | 0 |
| nepalipi-words | all-nepali | 4,092 | 70.9% | 70.9% | 91.3% | 0 | **0** | 0 |
| english-kept | mixed | 40,196 | 99.9% | 99.9% | 100.0% | 0 | **0** | 0 |
| english-in-nepali | all-nepali | 42,376 | 93.5% | 93.5% | 99.8% | 0 | **0** | 0 |
| realtext | mixed | 2,736 | 97.3% | 97.3% | 99.6% | 0 | **0** | 0 |
| realtext | all-nepali | 2,736 | 97.0% | 97.0% | 99.3% | 0 | **0** | 0 |
| nepalipi-sentences | mixed | 2,569 | 70.1% | 70.1% | 74.9% | 0 | **0** | 0 |
| nepalipi-sentences | all-nepali | 2,569 | 71.4% | 71.4% | 74.9% | 0 | **0** | 0 |
