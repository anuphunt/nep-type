import {getStore} from '@netlify/blobs';
import {handleRecording} from '../../record-server.mjs';

// Recordings stay in the site's private blob store. Previews keep theirs apart.
export default (request, context) => {
  const name = context.deploy?.context === 'production' ? 'voice-recordings' : 'voice-recordings-preview';
  return handleRecording(request, {save:(key, bytes, metadata) =>
    getStore(name).set(key, new Blob([bytes]), {metadata})});
};

export const config = {
  path:'/api/recording/:session/:clip',
  rateLimit:{windowLimit:60, windowSize:60, aggregateBy:['ip', 'domain']}
};
