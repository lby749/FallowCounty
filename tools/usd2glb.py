import sys,os,json,struct,glob
sys.path.insert(0,sys.argv[1])
import numpy as np
from pxr import Usd,UsdGeom,UsdShade,Gf
def conv(src,dst):
    st=Usd.Stage.Open(src); xc=UsdGeom.XformCache(); up=UsdGeom.GetStageUpAxis(st); mpu=UsdGeom.GetStageMetersPerUnit(st)
    nodes=[];meshes=[];mats=[];mi={};bv=[];acc=[];buf=b''
    def add(a,t,ct,tgt=34962):
        nonlocal buf
        b=a.tobytes(); 
        while len(buf)%4: buf+=b'\0'
        bv.append(dict(buffer=0,byteOffset=len(buf),byteLength=len(b))); buf+=b
        d=dict(bufferView=len(bv)-1,componentType=ct,count=len(a),type=t)
        if t=='VEC3': d['min']=a.min(0).tolist(); d['max']=a.max(0).tolist()
        acc.append(d); return len(acc)-1
    def mat(m):
        n=m.GetPrim().GetName() if m else 'default'
        if n in mi: return mi[n]
        c=[.5,.5,.5]
        if m:
            for ch in m.GetPrim().GetChildren():
                s=UsdShade.Shader(ch); i=s.GetInput('diffuseColor') if s else None
                if i and i.Get() is not None: c=list(i.Get())
        mats.append(dict(name=n,pbrMetallicRoughness=dict(baseColorFactor=[float(x) for x in c]+[1.0]))); mi[n]=len(mats)-1; return mi[n]
    for p in st.Traverse():
        if not p.IsA(UsdGeom.Mesh): continue
        m=UsdGeom.Mesh(p); pts=np.array(m.GetPointsAttr().Get(),dtype=np.float64); cnt=np.array(m.GetFaceVertexCountsAttr().Get()); idx=np.array(m.GetFaceVertexIndicesAttr().Get())
        M=np.array(xc.GetLocalToWorldTransform(p)); pts=(np.c_[pts,np.ones(len(pts))]@M)[:,:3]
        if up=='Z': pts=np.c_[pts[:,0],pts[:,2],-pts[:,1]]
        flip=(np.linalg.det(M[:3,:3])<0)!=(m.GetOrientationAttr().Get()=='leftHanded')
        st0=np.r_[0,np.cumsum(cnt)[:-1]]
        subs=UsdShade.MaterialBindingAPI(p).GetMaterialBindSubsets(); groups=[]
        if subs:
            for s in subs: groups.append((np.array(s.GetIndicesAttr().Get()),UsdShade.MaterialBindingAPI(s.GetPrim()).ComputeBoundMaterial()[0]))
        else: groups=[(np.arange(len(cnt)),UsdShade.MaterialBindingAPI(p).ComputeBoundMaterial()[0])]
        prims=[]
        for faces,mm in groups:
            tri=[]
            for f in faces:
                v=idx[st0[f]:st0[f]+cnt[f]]
                for k in range(1,cnt[f]-1): tri+= [v[0],v[k+1],v[k]] if flip else [v[0],v[k],v[k+1]]
            if not tri: continue
            P=pts[np.array(tri)]; n=np.cross(P[1::3]-P[0::3],P[2::3]-P[0::3]); n/=np.maximum(np.linalg.norm(n,axis=1,keepdims=True),1e-12); N=np.repeat(n,3,0)
            uvp=UsdGeom.PrimvarsAPI(p).GetPrimvar('st'); at={}
            if uvp and uvp.HasValue():
                U=np.array(uvp.ComputeFlattened(),dtype='f8'); fv=[]
                for f in faces:
                    r=list(range(st0[f],st0[f]+cnt[f])) if len(U)==len(idx) else list(idx[st0[f]:st0[f]+cnt[f]])
                    for k in range(1,cnt[f]-1): fv+=[r[0],r[k+1],r[k]] if flip else [r[0],r[k],r[k+1]]
                u=U[np.array(fv)]; u=np.repeat(u.reshape(-1,3,2).mean(1),3,0); u[:,1]=1-u[:,1]; at=dict(TEXCOORD_0=add(u.astype('f4'),'VEC2',5126))
            prims.append(dict(attributes=dict(at,POSITION=add(P.astype('f4'),'VEC3',5126),NORMAL=add(N.astype('f4'),'VEC3',5126)),material=mat(mm)))
        if prims:
            meshes.append(dict(primitives=prims)); par=p.GetParent().GetName(); nodes.append(dict(name=par+'__'+p.GetName(),mesh=len(meshes)-1))
    j=dict(asset=dict(version='2.0'),scene=0,scenes=[dict(nodes=list(range(len(nodes))))],nodes=nodes,meshes=meshes,materials=mats,accessors=acc,bufferViews=bv,buffers=[dict(byteLength=len(buf))])
    js=json.dumps(j).encode(); js+=b' '*(-len(js)%4); buf+=b'\0'*(-len(buf)%4)
    open(dst,'wb').write(b'glTF'+struct.pack('<II',2,28+len(js)+len(buf))+struct.pack('<I',len(js))+b'JSON'+js+struct.pack('<I',len(buf))+b'BIN\0'+buf)
    P=np.concatenate([np.frombuffer(buf,'f4',a['count']*3,bv[a['bufferView']]['byteOffset']).reshape(-1,3) for a in acc if a['type']=='VEC3'])
    print(os.path.basename(dst),up,mpu,np.round(P.min(0),2),np.round(P.max(0),2),[n['name'] for n in nodes][:6],[m['name'] for m in mats])
for d in ['Cars','PublicTransport','ZombieApocalypseKit','FarmBuildings']:
    for f in sorted(glob.glob(sys.argv[2]+'/'+d+'/S_*.usda')):
        try: conv(f,sys.argv[3]+'/'+d+'_'+os.path.basename(f)[2:-5]+'.glb')
        except Exception as e: print('ERR',f,e)
