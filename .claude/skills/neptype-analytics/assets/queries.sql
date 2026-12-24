-- name: cohorts
SELECT concat(toString(toDate(first_open)), ',', coalesce(ver, 'unknown'), ',', arrayStringConcat(arrayMap(x -> toString(x), [
  count(), countIf(st), countIf(st AND seen), countIf(st AND seen AND ps), countIf(st AND seen AND ps AND pc),
  countIf(pc OR kd), countIf(pc OR kd OR pad), countIf(ps AND NOT seen), countIf(later), countIf(notseen),
  countIf(pad), countIf(took), countIf(help), countIf(other), countIf(blocked),
  countIf(toDate(first_open) <= toDate('{TODAY}') - 2),
  countIf(toDate(first_open) <= toDate('{TODAY}') - 2 AND has(open_days, toDate(first_open) + 1))]), ',')) AS csv_row
FROM (
  SELECT person_id,
    minIf(timestamp, event = 'neptype_ios_app_opened') AS first_open,
    argMinIf(properties.app_version, timestamp, event = 'neptype_ios_app_opened') AS ver,
    countIf(event = 'neptype_ios_app_opened') > 0 AS opened,
    countIf(event = 'neptype_ios_keyboard_settings_opened') > 0 AS st,
    countIf(event = 'neptype_ios_setup_keyboard_seen') > 0 AS seen,
    countIf(event = 'neptype_ios_practice_started') > 0 AS ps,
    countIf(event = 'neptype_ios_practice_completed') > 0 AS pc,
    countIf(event = 'neptype_keyboard_day') > 0 AS kd,
    countIf(event = 'neptype_ios_pad_used') > 0 AS pad,
    countIf(event IN ('neptype_ios_output_copied', 'neptype_ios_share_opened')) > 0 AS took,
    countIf(event = 'neptype_ios_setup_later') > 0 AS later,
    countIf(event = 'neptype_ios_setup_keyboard_not_seen') > 0 AS notseen,
    countIf(event = 'neptype_ios_help_opened') > 0 AS help,
    countIf(event = 'neptype_ios_practice_other_keyboard') > 0 AS other,
    countIf(event = 'neptype_ios_practice_blocked_not_enabled') > 0 AS blocked,
    groupUniqArrayIf(toDate(timestamp), event = 'neptype_ios_app_opened') AS open_days
  FROM events
  WHERE {BASE} AND properties.platform = 'ios'
  GROUP BY person_id)
WHERE opened
GROUP BY toDate(first_open), ver
ORDER BY toDate(first_open), ver
LIMIT 500

-- name: daily
SELECT concat(toString(toDate(timestamp)), ',', arrayStringConcat(arrayMap(x -> toString(x), [
  uniqIf(person_id, event = 'neptype_ios_app_opened'), uniqIf(person_id, event = 'neptype_ios_pad_used'),
  uniqIf(person_id, event = 'neptype_ios_output_copied'), uniqIf(person_id, event = 'neptype_ios_share_opened'),
  countIf(event = 'neptype_pageview'), countIf(event = 'neptype_tool_used'), countIf(event = 'neptype_tool_output_copied'),
  countIf(event = 'neptype_download_clicked' AND properties.platform = 'iOS'),
  countIf(event = 'neptype_download_clicked' AND properties.platform = 'macOS'),
  countIf(event = 'neptype_download_clicked' AND properties.platform = 'Windows'),
  uniqIf(person_id, event = 'neptype_android_app_opened'),
  uniqIf(person_id, event = 'neptype_keyboard_day' AND properties.platform = 'ios'),
  uniqIf(person_id, event = 'neptype_keyboard_day' AND properties.platform = 'android'),
  sumIf(toFloat(properties.word_count), event = 'neptype_ios_words_typed')]), ',')) AS csv_row
FROM events
WHERE {BASE}
GROUP BY toDate(timestamp)
ORDER BY toDate(timestamp)
LIMIT 500

-- name: windows
SELECT if(event IN ('neptype_ios_output_copied', 'neptype_ios_share_opened'), 'ios_took_text_out', event) AS k,
  uniqIf(person_id, toDate(timestamp) >= toDate('{TODAY}') - 6) AS u7,
  uniqIf(person_id, toDate(timestamp) >= toDate('{TODAY}') - 29) AS u30,
  uniqIf(person_id, toDate(timestamp) >= toDate('{TODAY}') - 89) AS u90
FROM events
WHERE {BASE} AND event IN ('neptype_ios_app_opened', 'neptype_ios_output_copied', 'neptype_ios_share_opened',
  'neptype_ios_practice_completed', 'neptype_ios_practice_started', 'neptype_ios_setup_keyboard_not_seen',
  'neptype_ios_setup_keyboard_seen', 'neptype_ios_setup_later', 'neptype_ios_setup_guide_opened',
  'neptype_ios_pad_used', 'neptype_pageview', 'neptype_tool_used', 'neptype_tool_output_copied')
GROUP BY k
ORDER BY k

-- name: choices
SELECT toDate(timestamp) AS day, countIf(properties.choice_rank = 'first') AS r1,
  countIf(properties.choice_rank = 'second') AS r2, countIf(properties.choice_rank = 'third') AS r3,
  countIf(properties.choice_rank = 'fourth_plus') AS r4, countIf(properties.choice_rank = 'original') AS r_original,
  countIf(properties.choice_rank IS NULL AND properties.choice_kind = 'suggestion') AS kind_suggestion,
  countIf(properties.choice_rank IS NULL AND properties.choice_kind = 'original') AS kind_original
FROM events
WHERE {BASE} AND event = 'neptype_ios_suggestion_selected'
GROUP BY day
ORDER BY day
LIMIT 500

-- name: versions
SELECT properties.app_version AS version,
  uniqIf(person_id, event = 'neptype_ios_app_opened' AND toDate(timestamp) >= toDate('{TODAY}') - 6) AS people_7d,
  countIf(properties.latency_bucket = 'under_16ms') AS l16, countIf(properties.latency_bucket = '16_to_49ms') AS l49,
  countIf(properties.latency_bucket = '50_to_149ms') AS l149, countIf(properties.latency_bucket = '150ms_plus') AS l150,
  sumIf(toFloat(properties.crash_count), event = 'neptype_ios_diagnostic_received') AS crashes,
  sumIf(toFloat(properties.hang_count), event = 'neptype_ios_diagnostic_received') AS hangs,
  sumIf(toFloat(properties.normal_exits), event = 'neptype_ios_exit_health_received') AS normal_exits,
  sumIf(toFloat(properties.crash_exits), event = 'neptype_ios_exit_health_received') AS crash_exits,
  sumIf(toFloat(properties.watchdog_exits), event = 'neptype_ios_exit_health_received') AS watchdog_exits,
  sumIf(toFloat(properties.memory_exits), event = 'neptype_ios_exit_health_received') AS memory_exits
FROM events
WHERE {BASE} AND properties.platform = 'ios'
GROUP BY version
ORDER BY version

-- name: android
SELECT toDate(first_open) AS day, count() AS installs, countIf(kbd_on) AS on_n, countIf(typed) AS typed_n,
  countIf(typed OR pad) AS any_n
FROM (
  SELECT person_id,
    minIf(timestamp, event = 'neptype_android_app_opened') AS first_open,
    countIf(event = 'neptype_android_app_opened') > 0 AS opened,
    countIf(event = 'neptype_android_setup_keyboard_seen' OR (event = 'neptype_android_keyboard_status'
      AND toString(properties.keyboard_enabled) = 'true')) > 0 AS kbd_on,
    countIf(event IN ('neptype_android_practice_completed', 'neptype_keyboard_day')) > 0 AS typed,
    countIf(event = 'neptype_android_pad_used') > 0 AS pad
  FROM events
  WHERE {BASE} AND properties.platform = 'android'
  GROUP BY person_id)
WHERE opened
GROUP BY day
ORDER BY day
LIMIT 500

-- name: traffic
SELECT multiIf(event = 'neptype_ios_acquisition_source', 'source', 'page') AS kind,
  if(event = 'neptype_ios_acquisition_source', toString(properties.source),
    replaceOne(toString(properties.$current_url), 'https://neptype.com', '')) AS label,
  if(kind = 'source', uniq(person_id), countIf(event = 'neptype_pageview')) AS a,
  countIf(event = 'neptype_tool_used') AS b, countIf(event = 'neptype_download_clicked') AS c
FROM events
WHERE {BASE} AND event IN ('neptype_ios_acquisition_source', 'neptype_pageview', 'neptype_tool_used', 'neptype_download_clicked')
GROUP BY kind, label
ORDER BY kind, a DESC
LIMIT 100

-- name: referrers
SELECT if(coalesce(toString(properties.$referrer), '') IN ('', '$direct'), 'direct / other', toString(properties.$referrer)) AS label,
  count() AS views
FROM events
WHERE {BASE} AND event = 'neptype_pageview'
GROUP BY label
ORDER BY views DESC
LIMIT 100

-- name: check
SELECT uniqIf(person_id, event = 'neptype_ios_app_opened') AS installs,
  countIf(event = 'neptype_pageview') AS views, countIf(event = 'neptype_tool_used') AS tool_uses,
  countIf(event = 'neptype_download_clicked' AND properties.platform IN ('iOS', 'macOS', 'Windows')) AS download_clicks,
  countIf(event = 'neptype_ios_suggestion_selected') AS word_taps,
  uniqIf(person_id, event = 'neptype_android_app_opened') AS android_installs,
  sumIf(toFloat(properties.word_count), event = 'neptype_ios_words_typed') AS words,
  countIf(event = 'neptype_ios_conversion_measured') AS conversions
FROM events
WHERE {BASE}
