"""Generate the sample picture shown on each style card.

Uses Cloudflare Workers AI (FLUX.2 klein) text-to-image with a fictional
person per style, so visitors can see what each style looks like.

  CF_ACCOUNT_ID=... CF_API_TOKEN=... python3 tool/generate_previews.py [style_id ...]

Without style ids every style is regenerated. Needs Pillow (pip install pillow).
Credentials come from the environment and are never stored in the repo.
"""
import json, re, sys, base64, uuid, urllib.request, concurrent.futures as cf, io
from PIL import Image
import os
ROOT=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT=os.path.join(ROOT,'assets','previews')+os.sep
src=open(os.path.join(ROOT,'lib','styles','ai_styles.dart')).read()
body=src[src.index('const kAiStyles'):src.index('/// The booth')]
styles=[]
for blk in body.split('AiStyle(')[1:]:
    sid=re.search(r"id: '([^']+)'",blk).group(1)
    photoreal='photoreal: true' in blk
    m=re.search(r"look:\s*((?:'(?:[^'\\]|\\.)*'\s*)+)",blk)
    look=''.join(re.findall(r"'((?:[^'\\]|\\.)*)'",m.group(1))).replace("\\'","'")
    styles.append((sid,photoreal,look))
subjects=[
 'a confident young South Asian man with short black hair and a trimmed beard',
 'a young East Asian woman with shoulder-length black hair',
 'a Black woman in her thirties with natural curly hair',
 'a middle-aged white man with grey stubble and glasses',
 'a young Latina woman with long wavy brown hair',
 'a young Middle Eastern man with dark curly hair',
 'a South Asian woman in her twenties with long black hair',
 'a young Black man with a short fade haircut',
 'a red-haired young woman with freckles',
 'a Southeast Asian man in his thirties with neat short hair',
 'a white woman in her forties with a blonde bob',
 'a young Indian man with glasses and a friendly smile',
]
only=set(sys.argv[1:])
acc=os.environ['CF_ACCOUNT_ID']; tok=os.environ['CF_API_TOKEN']
URL=f'https://api.cloudflare.com/client/v4/accounts/{acc}/ai/run/@cf/black-forest-labs/flux-2-klein-4b'
def gen(i_style):
    i,(sid,photoreal,look)=i_style
    subj=subjects[i%len(subjects)]
    if sid=='cyborg': subj='a young man with short dark hair wearing a sleek dark high-collar techwear jacket'
    prompt=(f'Premium AI photo booth result: {subj} portrayed as {look}. '
            + ('Photorealistic, natural real face and skin. ' if photoreal else 'The person stays recognisable in the style. ')
            + 'Vertical portrait, upper body, centred, looking towards the camera, award-winning quality, '
              'cinematic lighting. No text, no letters, no logos, no watermark.')
    b='----b'+uuid.uuid4().hex
    parts=[]
    for k,v in [('prompt',prompt),('width','768'),('height','1024')]:
        parts.append(f'--{b}\r\nContent-Disposition: form-data; name="{k}"\r\n\r\n{v}\r\n'.encode())
    parts.append(f'--{b}--\r\n'.encode())
    req=urllib.request.Request(URL,data=b''.join(parts),method='POST',headers={
        'Authorization':'Bearer '+tok,'Content-Type':'multipart/form-data; boundary='+b,'User-Agent':'booth-preview/1.0'})
    try:
        r=json.load(urllib.request.urlopen(req,timeout=120))
        img=Image.open(io.BytesIO(base64.b64decode(r['result']['image']))).convert('RGB')
        img=img.resize((480,640),Image.LANCZOS)
        img.save(OUT+sid+'.jpg',quality=84,optimize=True,progressive=True)
        return f'ok {sid}'
    except Exception as e:
        body=getattr(e,'read',lambda:b'')().decode(errors='replace')[:300]
        return f'FAIL {sid}: {e} {body}'
def gen_retry(x):
    r=gen(x)
    return gen(x) if r.startswith('FAIL') else r
todo=[(i,s) for i,s in enumerate(styles) if not only or s[0] in only]
with cf.ThreadPoolExecutor(4) as ex:
    for res in ex.map(gen_retry,todo): print(res, flush=True)
