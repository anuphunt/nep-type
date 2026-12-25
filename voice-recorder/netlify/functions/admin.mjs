import {getStore} from '@netlify/blobs';
import {handleAdmin} from '../../admin-server.mjs';

export default (request, context) => {
  const suffix = context.deploy?.context === 'production' ? '' : '-preview';
  const recordings = getStore({name:'voice-recordings' + suffix, consistency:'strong'}), wrong = getStore({name:'voice-admin-tries' + suffix, consistency:'strong'});
  const {ADMIN_PASSCODE:passcode, ADMIN_SECRET:secret} = process.env;
  return handleAdmin(request, {passcode, secret,
    store:{
      list:async () => (await recordings.list()).blobs.map(({key}) => key),
      read:async key => { const file = await recordings.getWithMetadata(key, {type:'arrayBuffer'}); return file && {bytes:new Uint8Array(file.data), details:file.metadata}; }
    },
    tries:{take:async key => (await wrong.set(key, '1', {onlyIfNew:true})).modified, giveBack:key => wrong.delete(key)}});
};

export const config = {
  path:['/api/admin/sign-in', '/api/admin/people', '/api/admin/clip/:session/:clip']
};
