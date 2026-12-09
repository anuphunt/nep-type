# NepType accuracy check

Engine dictionary `77fb2c90cd99`, 1,680,616 cases in 990 s.

| Set | Mode | Cases | First choice before | First choice now | Top 5 now | Fixed | Broken | Fell out of top 5 |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| reviewed | mixed | 61,964 | 99.8% | 99.8% | 100.0% | 0 | **1** | 0 |
| reviewed | all-nepali | 61,964 | 99.8% | 99.8% | 100.0% | 0 | **1** | 0 |
| variants | mixed | 224,036 | 97.1% | 96.2% | 100.0% | 194 | **2058** | 0 |
| variants | all-nepali | 224,036 | 97.3% | 96.5% | 100.0% | 189 | **2076** | 0 |
| typos | mixed | 503,829 | 2.5% | 7.1% | 96.3% | 23503 | **68** | 866 |
| typos | all-nepali | 503,829 | 2.5% | 7.1% | 96.4% | 23519 | **68** | 855 |
| nepalipi-words | mixed | 4,092 | 62.3% | 62.0% | 90.0% | 4 | **13** | 0 |
| nepalipi-words | all-nepali | 4,092 | 71.7% | 71.4% | 91.2% | 5 | **15** | 0 |
| english-kept | mixed | 40,196 | 80.3% | 80.3% | 98.9% | 0 | **0** | 0 |
| english-in-nepali | all-nepali | 42,376 | 93.6% | 93.6% | 99.8% | 28 | **43** | 0 |
| realtext | mixed | 2,532 | 95.2% | 95.5% | 98.9% | 10 | **1** | 0 |
| realtext | all-nepali | 2,532 | 95.7% | 96.1% | 98.7% | 10 | **1** | 0 |
| nepalipi-sentences | mixed | 2,569 | 69.7% | 69.8% | 74.3% | 7 | **3** | 0 |
| nepalipi-sentences | all-nepali | 2,569 | 71.1% | 71.3% | 74.3% | 7 | **3** | 0 |

## Broken: right first before, not now (79)

| Set | Typed | First choice now | Expected |
|---|---|---|---|
| nepalipi-words|mixed | `pariskrit` | परिष्कृत | परिस्कृत |
| nepalipi-words|mixed | `pragya` | प्रज्ञा | प्राज्ञ |
| nepalipi-words|mixed | `rupbata` | रुपबाट | रूपबाट |
| nepalipi-words|mixed | `jag` | जग | जाग |
| nepalipi-words|mixed | `ser` | शेर | सेर |
| nepalipi-words|mixed | `kalama` | कालमा | कलामा |
| nepalipi-words|mixed | `jangali` | जंगली | जङ्गली |
| nepalipi-words|mixed | `ganga` | गंगा | गङ्गा |
| nepalipi-words|mixed | `sangitko` | संगीतको | सङ्गीतको |
| nepalipi-words|mixed | `sah` | शाह | साह |
| nepalipi-words|mixed | `shahid` | शहीद | शाहिद |
| nepalipi-words|mixed | `renuka` | रेणुका | रेनुका |
| nepalipi-words|mixed | `rana` | राणा | राना |
| nepalipi-words|all-nepali | `pariskrit` | परिष्कृत | परिस्कृत |
| nepalipi-words|all-nepali | `pragya` | प्रज्ञा | प्राज्ञ |
| nepalipi-words|all-nepali | `rupbata` | रुपबाट | रूपबाट |
| nepalipi-words|all-nepali | `jag` | जग | जाग |
| nepalipi-words|all-nepali | `ser` | शेर | सेर |
| nepalipi-words|all-nepali | `kalama` | कालमा | कलामा |
| nepalipi-words|all-nepali | `jangali` | जंगली | जङ्गली |
| nepalipi-words|all-nepali | `ganga` | गंगा | गङ्गा |
| nepalipi-words|all-nepali | `sangitko` | संगीतको | सङ्गीतको |
| nepalipi-words|all-nepali | `santos` | सन्तोष | सान्तोस |
| nepalipi-words|all-nepali | `sah` | शाह | साह |
| nepalipi-words|all-nepali | `linde` | लिँदै | लिन्डे |
| nepalipi-words|all-nepali | `shahid` | शहीद | शाहिद |
| nepalipi-words|all-nepali | `renuka` | रेणुका | रेनुका |
| nepalipi-words|all-nepali | `rana` | राणा | राना |
| english-in-nepali|all-nepali | `ant` | अन्त | एन्ट |
| english-in-nepali|all-nepali | `ban` | वन | बेन |
| english-in-nepali|all-nepali | `bat` | बाट | ब्याट |
| english-in-nepali|all-nepali | `bed` | वेद | बेड |
| english-in-nepali|all-nepali | `beeman` | विमान | बिमान |
| english-in-nepali|all-nepali | `cad` | चाड | क्याड |
| english-in-nepali|all-nepali | `dan` | दान | ड्यान |
| english-in-nepali|all-nepali | `des` | देश | डेस |
| english-in-nepali|all-nepali | `gear` | गएर | गिर |
| english-in-nepali|all-nepali | `gemma` | जेममा | जेम |
| english-in-nepali|all-nepali | `goon` | गुण | गुन |
| english-in-nepali|all-nepali | `hat` | हात | ह्याट |
| … | 39 more | | |

## Fixed (71)

| Set | Typed | First choice now | Expected |
|---|---|---|---|
| nepalipi-words|mixed | `manoranjanko` | मनोरञ्जनको | मनोरञ्जनको |
| nepalipi-words|mixed | `ana` | आना | आना |
| nepalipi-words|mixed | `birendra` | वीरेन्द्र | वीरेन्द्र |
| nepalipi-words|mixed | `melako` | मेलाको | मेलाको |
| nepalipi-words|all-nepali | `manoranjanko` | मनोरञ्जनको | मनोरञ्जनको |
| nepalipi-words|all-nepali | `ana` | आना | आना |
| nepalipi-words|all-nepali | `birendra` | वीरेन्द्र | वीरेन्द्र |
| nepalipi-words|all-nepali | `melako` | मेलाको | मेलाको |
| nepalipi-words|all-nepali | `powell` | पावेल | पावेल |
| english-in-nepali|all-nepali | `ching` | चिङ | चिङ |
| english-in-nepali|all-nepali | `eelam` | इलाम | इलाम |
| english-in-nepali|all-nepali | `gaar` | गर | गर |
| english-in-nepali|all-nepali | `haack` | हक | हक |
| english-in-nepali|all-nepali | `haak` | हक | हक |
| english-in-nepali|all-nepali | `hal` | हाल | हाल |
| english-in-nepali|all-nepali | `hani` | हानी | हानी |
| english-in-nepali|all-nepali | `herr` | हेर | हेर |
| english-in-nepali|all-nepali | `jaye` | जे | जे |
| english-in-nepali|all-nepali | `kal` | काल | काल |
| english-in-nepali|all-nepali | `kevin` | केभिन | केभिन |
| english-in-nepali|all-nepali | `laye` | ले | ले |
| english-in-nepali|all-nepali | `leana` | लिन | लिन |
| english-in-nepali|all-nepali | `lien` | लिन | लिन |
| english-in-nepali|all-nepali | `manish` | मानिस | मानिस |
| english-in-nepali|all-nepali | `mathie` | माथि | माथि |
| english-in-nepali|all-nepali | `mathy` | माथि | माथि |
| english-in-nepali|all-nepali | `pacyna` | पसिना | पसिना |
| english-in-nepali|all-nepali | `pathak` | पटक | पटक |
| english-in-nepali|all-nepali | `poul` | पुल | पुल |
| english-in-nepali|all-nepali | `pyka` | पिक | पिक |
| english-in-nepali|all-nepali | `raj` | राज | राज |
| english-in-nepali|all-nepali | `raz` | राज | राज |
| english-in-nepali|all-nepali | `sycara` | सिकार | सिकार |
| english-in-nepali|all-nepali | `syna` | सिन | सिन |
| english-in-nepali|all-nepali | `trinidad` | ट्रिनिडाड | ट्रिनिडाड |
| english-in-nepali|all-nepali | `vari` | भारी | भारी |
| english-in-nepali|all-nepali | `veta` | भेट | भेट |
| realtext|mixed | `mixed-4:20#2` | संगीत | संगीत |
| realtext|mixed | `sentences-2-context:38#5` | थिए | थिए |
| realtext|mixed | `sentences-4-patterns:15#4` | गए | गए |
| … | 31 more | | |
