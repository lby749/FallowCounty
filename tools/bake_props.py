# Merges every CC0 source model into one vertex-coloured mesh archive: assets/models/props.bin
# usage: python bake_props.py <download dir> <out file>
import sys,os,json,struct,glob
import numpy as np
from PIL import Image
S,OUT=sys.argv[1:3]
SETS=[('kf','ken/furniture/*.glb'),('ks','ken/survival/*.glb'),('fd','ken/food/*.glb'),('kc','ken/car/*.glb'),('wp','ken/weapon/*.glb'),('nt','ken/nature/*.glb'),('cr','ken/city-roads/*.glb'),
('qi','quat/house_interior_pack/*.glb'),('qs','quat/survival_pack/*.glb'),('cp','quat/crops_pack/*.glb'),('st','quat/street_pack/*.glb'),('fi','quat/fish_pack/*.glb'),
('uc','usdglb/Cars_*.glb'),('pt','usdglb/PublicTransport_*.glb'),('zk','usdglb/ZombieApocalypseKit_*.glb'),('fb','usdglb/FarmBuildings_*.glb')]
CT={5120:'i1',5121:'u1',5122:'i2',5123:'u2',5125:'u4',5126:'f4'}; NC={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}
IM={}
def lin(c): c=np.asarray(c,float); return np.where(c<=.04045,c/12.92,((c+.055)/1.055)**2.4)
def img(p):
    if p not in IM: IM[p]=lin(np.asarray(Image.open(p).convert('RGB'),float)/255)
    return IM[p]
def nodeM(n):
    if 'matrix' in n: return np.array(n['matrix'],float).reshape(4,4).T
    M=np.eye(4); t=n.get('translation',[0,0,0]); s=n.get('scale',[1,1,1]); x,y,z,w=n.get('rotation',[0,0,0,1])
    R=np.array([[1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w)],[2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w)],[2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)]])
    M[:3,:3]=R*np.array(s); M[:3,3]=t; return M
def load(p):
    b=open(p,'rb').read(); n=struct.unpack('<I',b[12:16])[0]; j=json.loads(b[20:20+n]); bn=b[28+n:]
    def acc(i):
        a=j['accessors'][i]; v=j['bufferViews'][a['bufferView']]; dt=np.dtype(CT[a['componentType']]); k=NC[a['type']]; o=v.get('byteOffset',0)+a.get('byteOffset',0); st=v.get('byteStride',0) or dt.itemsize*k
        r=np.lib.stride_tricks.as_strided(np.frombuffer(bn,'u1',(a['count']-1)*st+dt.itemsize*k,o),(a['count'],dt.itemsize*k),(st,1)).copy().view(dt).astype(float)
        if a.get('normalized') and dt.kind=='u': r/=np.iinfo(dt).max
        return r
    out={}
    def walk(i,M):
        nd=j['nodes'][i]; M=M@nodeM(nd)
        if 'mesh' in nd:
            for pr in j['meshes'][nd['mesh']]['primitives']:
                A=pr['attributes']; P=acc(A['POSITION']); N=acc(A['NORMAL']) if 'NORMAL' in A else np.zeros_like(P)
                ix=acc(pr['indices']).astype(int).ravel() if 'indices' in pr else np.arange(len(P))
                mt=j['materials'][pr['material']] if 'material' in pr else {}; pb=mt.get('pbrMetallicRoughness',{}); base=np.array(pb.get('baseColorFactor',[1,1,1,1])[:3]); C=np.tile(base,(len(P),1))
                t=pb.get('baseColorTexture'); im=None
                if t is not None and 'TEXCOORD_%d'%t.get('texCoord',0) in A:
                    g=j['images'][j['textures'][t['index']]['source']]
                    if 'uri' in g:
                        c=glob.glob(os.path.dirname(p)+'/**/'+os.path.basename(g['uri']),recursive=True)
                        if c: im=img(c[0])
                    else:
                        v=j['bufferViews'][g['bufferView']]; import io
                        im=lin(np.asarray(Image.open(io.BytesIO(bn[v.get('byteOffset',0):v.get('byteOffset',0)+v['byteLength']])).convert('RGB'),float)/255)
                    uv=acc(A['TEXCOORD_%d'%t.get('texCoord',0)])
                if im is None and mt.get('name','').startswith('Atlas') and 'TEXCOORD_0' in A: im=ATL; uv=acc(A['TEXCOORD_0'])
                if im is not None:
                    h,w=im.shape[:2]; u=np.clip((uv[:,0]%1.0*w).astype(int),0,w-1); v=np.clip((uv[:,1]%1.0*h).astype(int),0,h-1); C=im[v,u]*(base if im is not ATL else 1)
                nm=mt.get('name','').lower(); a=1.0
                if any(k in nm for k in('headlight','lights','lamp','bulb')) or nm in('light','emission'): a=0.0
                elif 'window' in nm or 'glass' in nm: a=.5; 
                elif 'brake' in nm or 'taillight' in nm: a=.25
                P2=(np.c_[P,np.ones(len(P))]@M.T)[:,:3]; N2=N@np.linalg.inv(M[:3,:3]); N2/=np.maximum(np.linalg.norm(N2,axis=1,keepdims=True),1e-9)
                ix=ix.reshape(-1,3)
                if np.linalg.det(M[:3,:3])<0: ix=ix[:,::-1]
                ix=ix.ravel(); out.setdefault(nd.get('name','n'),[]).append((P2[ix],N2[ix],C[ix],np.full(len(ix),a)))
        for c in nd.get('children',[]): walk(c,M)
    for r in j['scenes'][j.get('scene',0)]['nodes']: walk(r,np.eye(4))
    return {k:[np.concatenate([x[q] for x in v]) for q in range(4)] for k,v in out.items()}
ATL=img(S+'/usd/ZombieApocalypseKit/textures/T_ZombieAtlas_D.png')
blob=[];off=0;idx={};tt=0
def emit(name,parts,center=True):
    global off,tt
    P,N,C,A=[np.concatenate([p[q] for p in parts]) for q in range(4)]
    lo,hi=P.min(0),P.max(0); c=np.array([(lo[0]+hi[0])/2,lo[1],(lo[2]+hi[2])/2]) if center is True else center
    P=P-c; R=np.c_[np.round(P,4).astype('f4'),np.round(N,2).astype('f4'),np.clip(C,0,1).round(3).astype('f4'),A.astype('f4')]
    U,inv=np.unique(R,axis=0,return_inverse=True); inv=inv.ravel()
    v=U[:,:3].astype('f4').tobytes(); n=U[:,3:6].astype('f4').tobytes(); col=np.round(U[:,6:]*255).astype('u1') ; col=np.c_[np.round(np.sqrt(U[:,6:9])*255),np.round(U[:,9]*255)].astype('u1').tobytes(); i=inv[::1].reshape(-1,3)[:,::-1].astype('<i4').tobytes()
    idx[name]=dict(o=off,nv=len(U),ni=len(inv),lo=[round(float(x),3) for x in P.min(0)],hi=[round(float(x),3) for x in P.max(0)]); blob.extend([v,n,col,i]); off+=len(v)+len(n)+len(col)+len(i); tt+=len(inv)//3; return c
for pre,pat in SETS:
    for f in sorted(glob.glob(S+'/'+pat)):
        nm=os.path.basename(f)[:-4]
        if pre in('uc','pt','zk','fb'): nm=nm.split('_',1)[1]
        try: parts=load(f)
        except Exception as e: print('ERR',f,e); continue
        if not parts: continue
        name=pre+'_'+nm; wh={k:v for k,v in parts.items() if 'wheel' in k.lower()} if pre in('kc','uc','pt') or nm.startswith('Vehicle') else {}
        body=[v for k,v in parts.items() if k not in wh]
        if wh and body and 'wheel' not in nm.lower():
            c=emit(name,body+list(wh.values())); full=idx.pop(name); 
            emit(name,body,c); idx[name]['full']=[full['lo'],full['hi']]; idx[name]['wheels']=[]
            wl=[]
            for k,(P,N,C,A) in wh.items():
                if P[:,0].max()-P[:,0].min()>(full['hi'][0]-full['lo'][0])*.6:
                    T=P.reshape(-1,3,3); Nn=N.reshape(-1,3,3); Cc=C.reshape(-1,3,3); m=T[:,:,0].mean(1)-c[0]
                    for s in(m<0,m>=0): wl.append((T[s].reshape(-1,3),Nn[s].reshape(-1,3),Cc[s].reshape(-1,3),A[:s.sum()*3]))
                else: wl.append((P,N,C,A))
            for q,w in enumerate(wl):
                if len(w[0])==0: continue
                ct=(w[0].min(0)+w[0].max(0))/2
                emit(name+'_w%d'%q,[w],ct); idx[name]['wheels'].append([name+'_w%d'%q]+[round(float(x),3) for x in ct-c])
        else: emit(name,list(parts.values()))
h=json.dumps(idx,separators=(',',':')).encode(); h+=b' '*(-len(h)%4)
open(OUT,'wb').write(struct.pack('<I',len(h))+h+b''.join(blob)); print(len(idx),'props',tt,'tris',(off+len(h))//1024,'KB')
