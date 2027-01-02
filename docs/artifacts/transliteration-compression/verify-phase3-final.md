# NepType accuracy check

Engine dictionary `50051e166812`, 101,346 cases in 34 s.

| Set | Mode | Cases | First choice before | First choice now | Top 5 now | Fixed | Broken | Fell out of top 5 |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| nepalipi-words | mixed | 4,092 | 61.3% | 61.3% | 90.1% | 0 | **0** | 0 |
| nepalipi-words | all-nepali | 4,092 | 70.9% | 80.9% | 92.2% | 408 | **0** | 0 |
| english-kept | mixed | 40,196 | 99.9% | 99.9% | 100.0% | 0 | **0** | 0 |
| english-in-nepali | all-nepali | 42,356 | 93.5% | 93.5% | 99.8% | 0 | **0** | 0 |
| realtext | mixed | 2,736 | 97.3% | 97.3% | 99.6% | 0 | **0** | 0 |
| realtext | all-nepali | 2,736 | 97.0% | 97.0% | 99.3% | 0 | **0** | 0 |
| nepalipi-sentences | mixed | 2,569 | 70.1% | 90.8% | 95.6% | 532 | **0** | 0 |
| nepalipi-sentences | all-nepali | 2,569 | 71.4% | 93.5% | 97.0% | 568 | **0** | 0 |

## Fixed (1,508)

| Set | Typed | First choice now | Expected |
|---|---|---|---|
| nepalipi-words|all-nepali | `pariskrit` | परिस्कृत | परिस्कृत |
| nepalipi-words|all-nepali | `sangathanharumadhye` | संगठनहरूमध्ये | संगठनहरूमध्ये |
| nepalipi-words|all-nepali | `gairehekaharulai` | गइरहेकाहरूलाई | गइरहेकाहरूलाई |
| nepalipi-words|all-nepali | `kandaharuka` | काँडाहरूका | काँडाहरूका |
| nepalipi-words|all-nepali | `sayafoot` | सयफुट | सयफुट |
| nepalipi-words|all-nepali | `kutuhaltako` | कुतूहलताको | कुतूहलताको |
| nepalipi-words|all-nepali | `gunharumadhye` | गुणहरूमध्ये | गुणहरूमध्ये |
| nepalipi-words|all-nepali | `bahraun` | बाह्रौं | बाह्रौं |
| nepalipi-words|all-nepali | `dibrugarhma` | डिब्रुगढमा | डिब्रुगढमा |
| nepalipi-words|all-nepali | `hotelharusamma` | होटेलहरूसम्म | होटेलहरूसम्म |
| nepalipi-words|all-nepali | `akhyanharulai` | आख्यानहरूलाई | आख्यानहरूलाई |
| nepalipi-words|all-nepali | `painjelsamma` | पाइञ्जेलसम्म | पाइञ्जेलसम्म |
| nepalipi-words|all-nepali | `ruchi` | रूचि | रूचि |
| nepalipi-words|all-nepali | `kaansya` | काँस्य | काँस्य |
| nepalipi-words|all-nepali | `jiwanawasana` | जीवनावसान | जीवनावसान |
| nepalipi-words|all-nepali | `prempratiksha` | प्रेमप्रतिक्षा | प्रेमप्रतिक्षा |
| nepalipi-words|all-nepali | `devwanika` | देववाणीका | देववाणीका |
| nepalipi-words|all-nepali | `delhiko` | दिल्लीको | दिल्लीको |
| nepalipi-words|all-nepali | `thaalyaun` | थाल्यौं | थाल्यौं |
| nepalipi-words|all-nepali | `tapainharusita` | तपाईँहरूसित | तपाईँहरूसित |
| nepalipi-words|all-nepali | `panchayatma` | पञ्चायतमा | पञ्चायतमा |
| nepalipi-words|all-nepali | `shrotasanga` | श्रोतासँग | श्रोतासँग |
| nepalipi-words|all-nepali | `bhashikaharulai` | भाषिकाहरूलाई | भाषिकाहरूलाई |
| nepalipi-words|all-nepali | `nishkriyatako` | निष्क्रियाताको | निष्क्रियाताको |
| nepalipi-words|all-nepali | `basnechhaun` | बस्नेछौं | बस्नेछौं |
| nepalipi-words|all-nepali | `turunta` | तुरून्त | तुरून्त |
| nepalipi-words|all-nepali | `sarvopari` | सर्वोपरी | सर्वोपरी |
| nepalipi-words|all-nepali | `banieka` | बनिएका | बनिएका |
| nepalipi-words|all-nepali | `monovigyanadwara` | मनोविज्ञानद्वारा | मनोविज्ञानद्वारा |
| nepalipi-words|all-nepali | `consultative` | कन्सलटेटिभ | कन्सलटेटिभ |
| nepalipi-words|all-nepali | `tikapurka` | टीकापुरका | टीकापुरका |
| nepalipi-words|all-nepali | `arkopattiko` | अर्कोपट्टिको | अर्कोपट्टिको |
| nepalipi-words|all-nepali | `bhanchhaun` | भन्छौं | भन्छौं |
| nepalipi-words|all-nepali | `tyangkiharuko` | ट्याङ्कीहरूको | ट्याङ्कीहरूको |
| nepalipi-words|all-nepali | `budhiko` | बूढीको | बूढीको |
| nepalipi-words|all-nepali | `pragya` | प्राज्ञ | प्राज्ञ |
| nepalipi-words|all-nepali | `unionharulai` | युनियनहरूलाई | युनियनहरूलाई |
| nepalipi-words|all-nepali | `bandharule` | ब्याण्डहरूले | ब्याण्डहरूले |
| nepalipi-words|all-nepali | `baahraun` | बाह्रौं | बाह्रौं |
| nepalipi-words|all-nepali | `tapaainharusita` | तपाईँहरूसित | तपाईँहरूसित |
| … | 1,468 more | | |
