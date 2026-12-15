import {getStore} from '@netlify/blobs';
import {handleReport} from '../../report-server.mjs';
import {fileIssue} from '../../report-github.mjs';

// Every report is kept in the site's private blob store first, then filed in the private GitHub
// repository when one is set up. Previews keep theirs apart and label their issues.
export default (request, context) => {
  const preview = context.deploy?.context !== 'production', suffix = preview ? '-preview' : '';
  const {REPORTS_GITHUB_REPO:repo, REPORTS_GITHUB_TOKEN:token} = process.env;
  const index = () => getStore({name:'report-issues' + suffix, consistency:'strong'});
  return handleReport(request, {
    save:(key, report) => getStore('reports' + suffix).setJSON(key, report),
    file:repo && token ? report => fileIssue(report, {repo, token, preview,
      issues:{get:key => index().get(key), set:(key, number) => index().set(key, number)}}) : undefined
  });
};

export const config = {
  path:'/api/report',
  rateLimit:{windowLimit:10, windowSize:60, aggregateBy:['ip', 'domain']}
};
