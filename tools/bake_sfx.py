# Selects, trims, normalises (ffmpeg) CC0 recordings and synthesises the missing ones. usage: bake_sfx.py <oga dir> <out dir>
import sys,subprocess,os,numpy as np,io,wave
from concurrent.futures import ThreadPoolExecutor
S,O=sys.argv[1:3]; SR=44100
a,m,b,r,l,h,f,w='x_100-CC0-SFX_0/ x_100-CC0-wood-metal-SFX/ x_25-CC0-bang-sfx/ x_80-CC0-RPG-SFX_0/ x_sfx_loops/ x_sfx_100_v2/sfx100v2_ x_sfx_breaking_and_falling/bfh1_ x_water-splash-slime-sfx/'.split()
M={'step_wood':[h+'footstep_wood_0%d'%i for i in(1,2,3,4)],'step_hard':[h+'footstep_01',h+'footstep_02'],'step_wet':[h+'footstep_wet_0%d'%i for i in(1,2,3)],
'door_open':[a+'door_open',m+'door_open_01'],'door_close':[a+'door_close_01',a+'door_close_02',a+'door_close_03'],'door_bang':[m+'wood_slam_0%d'%i for i in(1,2,3,4)],'lock':[r+'lock_01',r+'lock_02'],
'glass':[f+'glass_breaking_0%d'%i for i in(1,2,3,4)],'wood_break':[f+'wood_breaking_0%d'%i for i in(1,2,3,4)],'wood_hit':[m+'wood_hit_0%d'%i for i in(1,2,3,4)],'hammer':[m+'hammer_0%d'%i for i in(1,2,3,4)],
'metal_hit':[f+'metal_hit_0%d'%i for i in(1,2,3,4)],'crash':[f+'metal_falling_01',f+'metal_falling_02'],'flesh':[f+'hit_0%d'%i for i in(1,2,3,4)],'swing':[h+'air_01',h+'air_02',h+'air_03'],'pistol':[b+'shot_01',b+'shot_02'],'shotgun':[b+'bang_01',b+'bang_04'],'rifle':[b+'shot_03',b+'bang_07'],
'tools':[m+'tools_0%d'%i for i in(1,3,5,7)],'saw':[l+'saw'],'cloth':[a+'paper_01',a+'paper_02'],'rummage':[a+'wooded_box_open',h+'items_01',h+'items_02'],'dish':[a+'dishes_01',a+'dishes_02'],'drink':[w+'bubble_01',w+'bubble_02'],'splash':[w+'splash_01',w+'splash_05'],'click':[a+'switch_01'],'switch':[a+'switch_02'],'page':[r+'book_01',r+'book_02'],
'gen_loop':[l+'machine_03'],'boil_loop':[l+'water_boiling'],'water_loop':[l+'water_flowing'],'alarm_loop':[l+'alarm_01'],'house_alarm_loop':[l+'alarm_02'],'static_loop':[l+'noise_01'],'fridge_loop':[l+'machine_06'],'thunder':[h+'thunder_01'],'slime':[w+'slime_01',w+'slime_05'],'reload':[m+'metal_spring_01',m+'metal_open_01'],'dry':[m+'metal_close_01'],'chop':[m+'wood_hammer_01',m+'wood_hammer_02'],'fall':[f+'falling_01',f+'falling_02'],'z_die':[r+'creature_die_01',r+'creature_hurt_02'],'z_attack':[r+'creature_hurt_01',r+'creature_monster_02'],'dig':[r+'stones_01',r+'stones_02']}
J=[]
for k,v in M.items():
    for i,x in enumerate(v): J.append((S+'/'+x+'.ogg',f'{k}_{i}' if len(v)>1 or not k.endswith('loop') else k,'loop' in k,[]))
for i in range(1,25): J.append((f'{S}/x_zombies/zombies/zombie-{i}.wav',f'z_moan_{i-1}',False,[]))
J+=[(S+'/x_Rain%20OGG/1.ogg','rain_loop',True,['-t','40']),(S+'/rain_on_window_loop.wav','rain_in_loop',True,['-t','30']),(S+'/helicopter.mp3','heli_loop',True,['-t','20']),(S+'/storm_3_siren.ogg','siren',False,['-t','30']),(S+'/crickets_1.mp3','crickets_loop',True,['-t','30']),(S+'/loop_0.wav','engine_loop',True,[]),(S+'/loop_3_0.wav','engine_hi_loop',True,[]),(S+'/wind1.wav','wind_loop',True,['-t','40']),(S+'/wind3.wav','wind2_loop',True,['-t','40']),(S+'/fire-1.ogg','fire_loop',True,['-t','20'])]
for i in range(4): J.append((S+'/SnowWalk.ogg',f'step_snow_{i}',False,['-ss',str(.6+i*.62),'-t','0.45']))
def go(j):
    s,n,lp,x=j; st=n.split('_')[0] in('rain','wind','wind2','crickets'); fl=('' if lp else 'silenceremove=start_periods=1:start_threshold=-48dB,')+'loudnorm=I=-20:TP=-2'
    e=subprocess.run(['ffmpeg','-v','error','-y',*x[:0],'-i',s,*x,'-af',fl,'-ac','2' if st else '1','-ar','44100','-c:a','libvorbis','-q:a','4',f'{O}/{n}.ogg'],capture_output=True,text=True)
    return n+' '+e.stderr[:160] if e.returncode else None
with ThreadPoolExecutor(12) as ex: print([x for x in ex.map(go,J) if x])
def out(n,x,ch=1):
    x=np.asarray(x); x=x/np.abs(x).max()*.7; p=(x*32767).astype('<i2').tobytes(); subprocess.run(['ffmpeg','-v','error','-y','-f','s16le','-ar',str(SR),'-ac',str(ch),'-i','-','-c:a','libvorbis','-q:a','4',f'{O}/{n}.ogg'],input=p)
R=np.random.default_rng(4)
def filt(x,lo,hi):
    F=np.fft.rfft(x); q=np.fft.rfftfreq(len(x),1/SR); return np.fft.irfft(F*(1/(1+(lo/np.maximum(q,1))**4))*(1/(1+(q/hi)**4)),len(x))
for i in range(4):
    n=int(.26*SR); t=np.arange(n)/SR; e=np.clip(t/.03,0,1)*np.exp(-t*16)*(1+.6*np.sin(t*2*np.pi*(18+i*5))); out(f'step_grass_{i}',filt(R.normal(size=n),700,5200)*e)
    n=int(.2*SR); t=np.arange(n)/SR; out(f'eat_{i}',filt(R.normal(size=n),300,3000)*np.exp(-t*22)*(1+np.sin(t*2*np.pi*55)))
n=int(.5*SR); t=np.arange(n)/SR; out('hatch_0',np.sin(2*np.pi*60*t)*np.exp(-t*7)+.2*filt(R.normal(size=n),100,900)*np.exp(-t*9))
n=int(1.0*SR); t=np.arange(n)/SR; hb=lambda d:np.where(t>d,np.sin(2*np.pi*48*(t-d))*np.exp(-(t-d)*20)*(t>d),0); out('heart_loop',hb(.02)+.7*hb(.26))
# birds
n=int(14*SR); x=np.zeros((n,2))
for _ in range(34):
    s=int(R.uniform(0,n-SR)); f0=R.uniform(2300,4600); k=int(R.integers(2,7)); pan=R.uniform(.2,.8); g=R.uniform(.15,1)
    for q in range(k):
        d=int(R.uniform(.05,.11)*SR); tt=np.arange(d)/d; ph=2*np.pi*np.cumsum(f0*(1+.16*np.sin(np.pi*tt*R.uniform(.8,2)))/SR); c=np.sin(ph)*np.sin(np.pi*tt)**2*g; o=s+q*int(.13*SR)
        if o+d<n: x[o:o+d,0]+=c*pan; x[o:o+d,1]+=c*(1-pan)
out('birds_loop',x.ravel(),2)
# car horn
n=int(1.2*SR); t=np.arange(n)/SR; out('horn_0',(np.sign(np.sin(2*np.pi*392*t))*.5+np.sign(np.sin(2*np.pi*494*t))*.5)*np.clip(t/.02,0,1)*np.clip((1.2-t)/.05,0,1))
out('beep_0',np.sin(2*np.pi*880*t[:int(.12*SR)])*np.exp(-t[:int(.12*SR)]*14))
# music: seamless additive pads built from integer cycles over the loop length
def pad(name,notes,sec,trem,br,noise=0):
    n=int(sec*SR); t=np.arange(n)/SR; y=np.zeros((n,2))
    for f0,amp,st,ln in notes:
        for h in range(1,br+1):
            for ch in(0,1):
                fr=round(f0*h*(1+(ch-.5)*.0035)*sec)/sec; ph=R.uniform(0,6.28); env=np.exp(-((((t/sec-st+.5)%1)-.5)/ln)**2)
                y[:,ch]+=amp/h**1.7*np.sin(2*np.pi*fr*t+ph)*env*(1+.25*np.sin(2*np.pi*round(trem*sec*(1+h*.13))/sec*t+ph))
    if noise: 
        for ch in(0,1): y[:,ch]+=noise*filt(R.normal(size=n),60,500)*30
    out(name,y.ravel(),2)
A2=55.0; s=lambda k:A2*2**(k/12)
pad('mus_calm',[(s(0),.5,0,.6),(s(12),.5,.05,.13),(s(19),.35,.18,.12),(s(15),.4,.3,.13),(s(22),.3,.42,.12),(s(10),.45,.55,.13),(s(17),.35,.68,.12),(s(24),.25,.8,.1),(s(8),.45,.88,.12),(s(27),.18,.5,.08),(s(31),.12,.25,.07)],48,.12,6)
pad('mus_dread',[(s(-12),1,.0,.9),(s(-11),.4,.3,.2),(s(-5),.5,.6,.2),(s(1),.3,.8,.15),(s(6),.25,.15,.12),(s(13),.12,.45,.08)],36,.4,9,.02)
n=int(16*SR); t=np.arange(n)/SR; y=np.zeros(n)
for k in range(32):
    d=t-k*.5; e=np.where(d>0,np.exp(-np.maximum(d,0)*9),0); y+=e*np.sin(2*np.pi*(46+40*np.exp(-np.maximum(d,0)*30))*np.maximum(d,0))*(1 if k%4 in(0,3) else .45)
for f0 in(s(-12),s(-11),s(-6)): y+=.18*np.sign(np.sin(2*np.pi*round(f0*16)/16*t))*(.6+.4*np.sin(2*np.pi*t*2))
y=filt(y,20,900); out('mus_danger',np.repeat(y,2),2)
print(len(os.listdir(O)))
