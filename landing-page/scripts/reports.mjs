// Read the private reports: NETLIFY_SITE_ID=… NETLIFY_AUTH_TOKEN=… node scripts/reports.mjs [--preview]
import {getStore} from '@netlify/blobs';
import {summarize} from '../report-summary.mjs';

const {NETLIFY_SITE_ID:siteID, NETLIFY_AUTH_TOKEN:token} = process.env;
if (!siteID || !token) { console.error('Set NETLIFY_SITE_ID and NETLIFY_AUTH_TOKEN.'); process.exit(1); }
const store = getStore({name:process.argv.includes('--preview') ? 'reports-preview' : 'reports', siteID, token});
const {blobs} = await store.list();
const reports = [];
for (const {key} of blobs) { const report = await store.get(key, {type:'json'}); if (report) reports.push(report); }
console.log(summarize(reports));
