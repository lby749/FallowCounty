# 512px albedo(+roughness in alpha) and normal layers from ambientCG zips. usage: bake_tex.py <download dir> <out dir>
import sys,zipfile,io,numpy as np
from PIL import Image
L='Grass004 Ground037 Ground054 Ground048 Asphalt012 Asphalt025C PavingStones070 Gravel023 Concrete034 WoodFloor051 WoodFloor040 Tiles074 Tiles012 Carpet008 Plaster001 PaintedPlaster017 Wallpaper001A WoodSiding008 Bricks059 Planks012 RoofingTiles006 CorrugatedSteel005 Metal032 Rust004 Snow004 Fabric030'.split()
A=[];N=[]
for n in L:
    z=zipfile.ZipFile(f'{sys.argv[1]}/tex_{n}.zip'); g=lambda k:Image.open(io.BytesIO(z.read([x for x in z.namelist() if x.endswith(k)][0]))).resize((512,512),Image.LANCZOS)
    c=np.asarray(g('_Color.jpg').convert('RGB')); 
    try: r=np.asarray(g('_Roughness.jpg').convert('L'))
    except IndexError: r=np.full((512,512),200,'u1')
    print(n,(c.reshape(-1,3).mean(0)).round().astype(int),r.mean().round()); A.append(np.dstack([c,r])); N.append(np.asarray(g('_NormalGL.jpg').convert('RGB')))
Image.fromarray(np.concatenate(A)).save(sys.argv[2]+'/surf_a.png'); Image.fromarray(np.concatenate(N)).save(sys.argv[2]+'/surf_n.png')
