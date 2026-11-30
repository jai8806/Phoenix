"""Deploy app/build/web to Vercel (project phoenix-rvce).

Run from this session environment, where the Vercel token is injected by the
network proxy (no token in code):  python3 app/tool/deploy_web.py app/build/web
"""
import hashlib, json, os, ssl, sys, urllib.request
root = sys.argv[1]; ctx = ssl.create_default_context(cafile='/root/.ccr/ca-bundle.crt')
H = {'authorization': 'Bearer proxy-injected'}
def req(method, url, data=None, headers={}):
    u = 'https://api.vercel.com' + url + ('&' if '?' in url else '?') + 'teamId=team_4jN1J8P9u2ky4666woZP5Bg2'
    r = urllib.request.Request(u, data=data, method=method, headers={**H, **headers})
    try:
        with urllib.request.urlopen(r, context=ctx, timeout=300) as resp: return resp.status, json.loads(resp.read() or b'{}')
    except urllib.error.HTTPError as e: return e.code, json.loads(e.read() or b'{}')
files = []
for d, _, fs in os.walk(root):
    for f in fs:
        if f.endswith('.symbols') or f == '_redirects': continue
        p = os.path.join(d, f); b = open(p, 'rb').read(); sha = hashlib.sha1(b).hexdigest()
        st, body = req('POST', '/v2/files', b, {'content-type': 'application/octet-stream', 'x-vercel-digest': sha, 'content-length': str(len(b))})
        if st not in (200, 201): print('upload failed', p, st, body); sys.exit(1)
        files.append({'file': os.path.relpath(p, root), 'sha': sha, 'size': len(b)})
print('uploaded', len(files), 'files')
st, body = req('POST', '/v13/deployments?skipAutoDetectionConfirmation=1', json.dumps({
    'name': 'phoenix-rvce', 'project': 'phoenix-rvce', 'target': 'production', 'files': files,
    'projectSettings': {'framework': None, 'buildCommand': None, 'installCommand': None, 'outputDirectory': None}}).encode(),
    {'content-type': 'application/json'})
print(st, json.dumps({k: body.get(k) for k in ('id', 'url', 'readyState', 'alias', 'error')}, indent=1))
