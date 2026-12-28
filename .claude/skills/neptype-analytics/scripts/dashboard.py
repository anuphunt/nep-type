#!/usr/bin/env python3
"""Collect public figures, check saved PostHog results and build the private dashboard."""
import argparse, concurrent.futures, datetime as dt, json, re, subprocess, sys, urllib.request
from pathlib import Path

SKILL = Path(__file__).resolve().parents[1]
ROOT = Path(__file__).resolve().parents[4]
OUT = ROOT / '.neptype-analytics'
RUN = OUT / 'run'
APP_ID = '6829130224'  # public App Store ID
STORES = ('us np au ae sa kr jp my se gb ca in qa de fr it es nl be ch at dk no fi pt pl ie nz sg hk tw th '
          'ph id vn lk pk mv bt bh kw om il tr za ng ke eg br mx cl cy mt ro gr cz hu lu mo').split()
COHORT = ('installs s_settings s_on s_practice s_typed kbd_typed any_route practice_without_on setup_later '
          'not_found pad took_out help other_kbd blocked d1_eligible d1_returned').split()
DAILY = ('ios_active ios_typed ios_copied ios_shared web_visits web_typed web_copied c_ios c_mac c_win '
         'android kd_ios kd_and words').split()
RANKS = 'first second third fourth_plus original kind_suggestion kind_original'.split()
HEADERS = {'csv_row', 'day', 'k', 'version', 'kind', 'label', 'installs'}


def fail(message):
    sys.exit('error: ' + message)


def queries(cutoff):
    text = (SKILL / 'assets/queries.sql').read_text()
    base = (f"timestamp >= toDateTime('2026-11-01 00:00:00') AND timestamp < toDateTime('{cutoff}') "
            "AND properties.app = 'neptype' AND toString(properties.is_test) = 'false'")
    parts = re.split(r'^-- name: (\w+)\n', text, flags=re.M)[1:]
    return {n: ' '.join(q.replace('{BASE}', base).replace('{TODAY}', cutoff[:10]).split())
            for n, q in zip(parts[::2], parts[1::2])}


def rating(store):
    url = f'https://itunes.apple.com/lookup?id={APP_ID}&country={store}'
    for attempt in range(2):
        try:
            with urllib.request.urlopen(url, timeout=10) as response:
                found = json.load(response)['results']
            return store, (found[0] if found else {})
        except (OSError, ValueError):
            pass
    return store, None


def start(args):
    cutoff = args.cutoff or dt.datetime.now(dt.timezone.utc).strftime('%Y-%m-%d %H:%M:%S')
    if not re.fullmatch(r'\d{4}-\d\d-\d\d \d\d:\d\d:\d\d', cutoff):
        fail('cutoff must look like 2026-01-31 06:00:00 (UTC)')
    RUN.mkdir(parents=True, exist_ok=True)
    for old in RUN.glob('*.txt'):
        old.unlink()  # results of an earlier run must not mix with this one
    remote = subprocess.run(['git', 'remote', 'get-url', 'origin'], cwd=ROOT, capture_output=True, text=True, check=True).stdout
    repo = re.sub(r'(\.git)?\s*$', '', re.split(r'github\.com[:/]', remote)[-1])
    raw = subprocess.run(['gh', 'api', '--paginate', '--slurp', f'repos/{repo}/releases?per_page=100'],
                         capture_output=True, text=True, check=True).stdout
    releases = []
    for r in (x for page in json.loads(raw) for x in page):
        match = re.fullmatch(r'(mac|windows)-v(.+)', r['tag_name'])
        for a in r['assets']:
            if match and not r['draft'] and a['name'].endswith(('.dmg', '.exe')):
                releases.append(dict(platform=match[1], tag=r['tag_name'], version=match[2], published=r['published_at'][:10],
                                     asset=a['name'], downloads=a['download_count'], prerelease=r['prerelease']))
    with concurrent.futures.ThreadPoolExecutor(8) as pool:
        stores = dict(pool.map(rating, STORES))
    ratings = {s: dict(count=v['userRatingCount'], average=v['averageUserRating'])
               for s, v in stores.items() if v and v.get('userRatingCount')}
    live = next((v for v in stores.values() if v and v.get('version')), {})
    (RUN / 'public.json').write_text(json.dumps(dict(
        cutoff=cutoff, releases=sorted(releases, key=lambda r: r['published']), ratings=ratings,
        stores_failed=[s for s, v in stores.items() if v is None],
        ios=dict(version=live.get('version'), date=(live.get('currentVersionReleaseDate') or '')[:10]))))
    print(f'cutoff: {cutoff}\nsave each result to {RUN.relative_to(ROOT)}/<name>.txt\n')
    for name, sql in queries(cutoff).items():
        print(f'## {name}\ncall execute-sql ' + json.dumps(dict(
            query=sql, truncate=False, context='Noncanonical NepType product metrics for a private dashboard.')) + '\n')


def number(cell):
    return 0 if cell.strip() in ('', '(null)', 'null') else int(float(cell))


def pairs(keys, values):
    values = list(values)
    if len(values) != len(keys):
        fail(f'a row has {len(values)} values, expected {len(keys)}: {values}')
    return list(zip(keys, values))


def table(name):
    path = RUN / f'{name}.txt'
    if not path.exists():
        fail(f'missing {path.relative_to(ROOT)}')
    rows = [re.split(r'[|,]', line.strip()) for line in path.read_text().splitlines() if line.strip()]
    return [r for r in rows if r[0] not in HEADERS]


def previous(cutoff):
    """Data embedded in the newest dashboard that is older than this run."""
    best = {}
    for page in OUT.glob('dashboard*.html'):
        found = re.search(r'<script id="metrics"[^>]*>(.*?)</script>', page.read_text(), re.S)
        data = json.loads(found[1]) if found else {}
        stamp = data.get('generated_at', '')[:19].replace('T', ' ')
        if stamp and stamp < cutoff and stamp > best.get('generated_at', '')[:19].replace('T', ' '):
            best = data
    return best


def github(releases, before, today):
    totals = {p: sum(r['downloads'] for r in releases if r['platform'] == p) for p in ('mac', 'windows')}
    old = before.get('github', {})
    if old.get('totals'):
        daily = [dict(r) for r in old['daily']]
        added = {p: max(0, totals[p] - old['totals'][p]) for p in totals}
        if daily and daily[-1]['date'] == today:
            for p in added:
                daily[-1][p] += added[p]
        elif any(added.values()):
            daily.append(dict(date=today, **added))
    else:
        days = sorted({r['published'] for r in releases})
        daily = [dict(date=d, **{p: sum(r['downloads'] for r in releases if r['published'] == d and r['platform'] == p)
                                 for p in totals}) for d in days]
    latest = {p: next((r for r in reversed(releases) if r['platform'] == p), None) for p in totals}
    return dict(status='ok', totals=totals, releases=releases, daily=daily, latest=latest,
                previous_run=before.get('generated_at', '')[:10],
                self_update_since=old.get('self_update_since', {'mac': '0.1.8', 'windows': '0.1.5-preview.1'}))


def build(_):
    if not (RUN / 'public.json').exists():
        fail('run "start" first')
    public = json.loads((RUN / 'public.json').read_text())
    cutoff, today = public['cutoff'], public['cutoff'][:10]
    before = previous(cutoff)
    cohorts = [dict(cohort=r[0], version=r[1], **dict(pairs(COHORT, map(number, r[2:])))) for r in table('cohorts')]
    daily = [dict(date=r[0], **dict(pairs(DAILY, map(number, r[1:])))) for r in table('daily')]
    choices = [dict(date=r[0], rank=k, count=number(v)) for r in table('choices') for k, v in pairs(RANKS, r[1:]) if number(v)]
    versions = [(r[0], [number(c) for c in r[1:]]) for r in table('versions')]
    android = [dict(pairs(('date', 'installs', 'kbd_on', 'kbd_typed', 'any_route'), [r[0], *map(number, r[1:])])) for r in table('android')]
    total = lambda rows, *keys: sum(r[k] for r in rows for k in keys)
    speed = {k: sum(v[i] for _, v in versions) for i, k in enumerate(('under_16ms', '16_to_49ms', '50_to_149ms', '150ms_plus'), 1)}

    names = 'installs views tool_uses download_clicks word_taps android_installs words conversions'.split()
    # The check row starts with a number, unlike its header.
    expected = dict(pairs(names, map(number, table('check')[0])))
    actual = dict(pairs(names, (total(cohorts, 'installs'), total(daily, 'web_visits'), total(daily, 'web_typed'),
                              total(daily, 'c_ios', 'c_mac', 'c_win'), total(choices, 'count'),
                              total(android, 'installs'), total(daily, 'words'), sum(speed.values()))))
    wrong = [f'{k}: rows {actual[k]}, total {expected[k]}' for k in names if actual[k] != expected[k]]
    if wrong:
        fail('saved rows do not match the check totals\n  ' + '\n  '.join(wrong))

    installs = {}
    for r in cohorts:
        installs[r['cohort']] = installs.get(r['cohort'], 0) + r['installs']
    windows = {r[0]: [number(c) for c in r[1:]] for r in table('windows')}
    windows['ios_any'] = windows['neptype_ios_app_opened']
    traffic = table('traffic')
    old_ph = before.get('posthog', {})
    ios_releases = list(old_ph.get('ios_releases', []))
    if public['ios']['version'] and public['ios']['version'] not in {r['version'] for r in ios_releases}:
        ios_releases.append(public['ios'])
    posthog = dict(
        status='ok', ios_cohorts=cohorts, ios_releases=ios_releases, choice_rank_daily=choices, latency_buckets=speed,
        android_installs=android,
        daily=[{**{k: d[k] for k in ['date'] + DAILY[:7]}, 'download_clicks': d['c_ios'] + d['c_mac'] + d['c_win']} for d in daily],
        web_download_clicks=[dict(date=d['date'], platform=n, count=d[k]) for d in daily
                             for k, n in (('c_ios', 'iOS'), ('c_mac', 'macOS'), ('c_win', 'Windows')) if d[k]],
        android_daily=[dict(date=d['date'], people=d['android']) for d in daily if d['android']],
        keyboard_days=[dict(date=d['date'], platform=p, people=d[k]) for d in daily for k, p in (('kd_and', 'android'), ('kd_ios', 'ios')) if d[k]],
        words_daily=[dict(date=d['date'], words=d['words']) for d in daily if d['words']],
        ios_installs_daily=[dict(date=d, new=n) for d, n in sorted(installs.items())],
        uniques_by_window={w: {k: dict(users=v[i]) for k, v in windows.items()} for i, w in enumerate(('7', '30', '90'))},
        ios_versions_7d={n: v[0] for n, v in versions if v[0]},
        health_by_version=[dict(version=n, **dict(pairs(('crashes', 'hangs', 'normal_exits', 'crash_exits', 'watchdog_exits', 'memory_exits'), v[5:])))
                           for n, v in versions],
        sources=[dict(surface='ios', source=r[1], people=number(r[2])) for r in traffic if r[0] == 'source'],
        web_pages=[dict(page=r[1], views=number(r[2]), tool_used=number(r[3]), download_clicks=number(r[4]))
                   for r in traffic if r[0] == 'page'],
        web_referrers=[dict(referrer=r[0], views=number(r[1])) for r in table('referrers')])
    count = sum(r['count'] for r in public['ratings'].values())
    ratings = dict(status='ok' if count else 'not checked', count=count, by_storefront=public['ratings'],
                   average=sum(r['count'] * r['average'] for r in public['ratings'].values()) / count if count else None)
    carried = {k: dict(before.get(k, {})) for k in ('app_store', 'reviews', 'benchmark')}
    for value in carried.values():
        if value.get('status') in ('ok', 'snapshot'):
            value['as_of'] = value.get('as_of') or before['generated_at'][:10]
    store = carried['app_store']
    if store.get('status') in ('ok', 'snapshot'):
        store['status'] = 'snapshot'
        store['through'] = max((r['date'] for r in store.get('daily', [])), default=store['as_of'])
    findings = []
    if (RUN / 'findings.json').exists():
        saved = json.loads((RUN / 'findings.json').read_text())
        findings = saved['items'] if saved.get('cutoff') == cutoff else []
    data = dict(generated_at=cutoff.replace(' ', 'T') + '+00:00', github=github(public['releases'], before, today),
                posthog=posthog, ratings=ratings, findings=findings, **carried)
    page = (SKILL / 'assets/template.html').read_text()
    marker = '"__METRICS__"'
    if page.count(marker) != 1:
        fail('template marker missing')
    out = OUT / f'dashboard-{today}.html'
    out.write_text(page.replace(marker, json.dumps(data, ensure_ascii=False, separators=(',', ':')).replace('</', '<\\/')))

    last = lambda a, b: sum(n for d, n in installs.items() if a <= (dt.date.fromisoformat(today) - dt.date.fromisoformat(d)).days <= b)
    rate = lambda a, b: f'{a:,} of {b:,} ({100 * a / b:.1f}%)' if b else 'no data'
    print(f'checks passed\nwrote {out.relative_to(ROOT)}\nprevious run: {before.get("generated_at", "none")}')
    print(f'iPhone installs: {expected["installs"]:,}; last 7 full days {last(1, 7)}, 7 before {last(8, 14)}')
    for label, key in (('settings', 's_settings'), ('keyboard on', 's_on'), ('practice', 's_practice'), ('practice finished', 's_typed'),
                       ('typed with keyboard', 'kbd_typed'), ('typed any way', 'any_route')):
        print(f'  {label}: {rate(total(cohorts, key), expected["installs"])}')
    print('next-day return:', rate(total(cohorts, 'd1_returned'), total(cohorts, 'd1_eligible')))
    for version in sorted({r['version'] for r in cohorts}):
        rows = [r for r in cohorts if r['version'] == version]
        if total(rows, 'installs') >= 20:
            print(f'  {version}: any way {rate(total(rows, "any_route"), total(rows, "installs"))}')
    ranked = [r for r in choices if not r['rank'].startswith('kind_')]
    print('first suggestion tapped:', rate(sum(r['count'] for r in ranked if r['rank'] == 'first'), total(ranked, 'count')))
    print('downloads:', data['github']['totals'], '| rating:', ratings['average'], 'from', count)
    print('not refreshed:', ', '.join(f'{k} ({v.get("as_of", "none")})' for k, v in carried.items()))
    if public['stores_failed']:
        print('ratings not read for:', ' '.join(public['stores_failed']))
    if not findings:
        print('no findings for this cutoff yet: write run/findings.json and build again')


parser = argparse.ArgumentParser(description=__doc__)
commands = parser.add_subparsers(required=True)
first = commands.add_parser('start')
first.add_argument('--cutoff', help='UTC time, for repeating a run')
first.set_defaults(run=start)
commands.add_parser('build').set_defaults(run=build)
arguments = parser.parse_args()
arguments.run(arguments)
