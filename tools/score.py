"""Render the three original seamless mixes. Run python tools/score.py assets/sfx."""
import sys,subprocess
import numpy as np
O=sys.argv[1]
SR=44100
def write_ogg(n,x,ch=1):
    x=np.asarray(x); x=x/np.abs(x).max()*.7; p=(x*32767).astype('<i2').tobytes(); subprocess.run(['ffmpeg','-v','error','-y','-f','s16le','-ar',str(SR),'-ac',str(ch),'-i','-','-c:a','libvorbis','-q:a','4',f'{O}/{n}.ogg'],input=p)
R=np.random.default_rng(4)
def filt(x,lo,hi):
    F=np.fft.rfft(x); q=np.fft.rfftfreq(len(x),1/SR); return np.fft.irfft(F*(1/(1+(lo/np.maximum(q,1))**4))*(1/(1+(q/hi)**4)),len(x))
def out(name,x,ch):
    # The drones stay below an intimate, slightly detuned felt piano and a bowed response.
    bed=x.reshape(-1,2)
    bed=bed/np.sqrt(np.mean(bed**2))
    voices=np.zeros_like(bed)
    def tone(start,key,level,decay,pan=0.,bow=False):
        t=np.arange(int(SR*min(6*decay,6)))/SR
        phase=2*np.pi*(440*2**((key-69)/12))*t
        attack=.22 if bow else .009
        note=np.zeros_like(t)
        for h,amp in enumerate([1,.38,.17,.10,.047,.022],1):
            ph=phase*h*(1+.00013*h*h)+(.045*h*np.sin(t*28) if bow else 0.)
            note+=amp*(np.sin(ph)+.42*np.sin(ph*1.0017))*np.exp(-t*(1+.19*h)/decay)
        note*=level*(1-np.exp(-t/attack))*np.minimum(1,(t[-1]-t)*12)
        for delay,gain in [(0,1),(.133,.12),(.267,.075),(.482,.057)]:
            i=(round((start+delay)*SR)+np.arange(len(t)))%len(bed)
            voices[i]+=note[:,None]*gain*np.array([1-pan,1+pan])
            pan=-pan
    if name=="mus_calm":
        for bar,root in enumerate([45,48,41,43,45,40,41,43]):
            start=6*bar
            tone(start,root+12,.48,2.3,-.21,True)
            tone(start+1.5,root+19,.29,1.8,.18,True)
            phrase=[[76,72,71,67,69],[67,74,76,72],[69,65,72,76,74],[71,69,62],
                    [72,76,79,71],[71,67,64,71,74],[69,72,65,67],[62,67,71,69]][bar]
            for j,key in enumerate(phrase):
                tone(start+[.08,.83,1.96,3.07,4.55][j],key,[.57,.29,.44,.41,.32][j],1.48,.15*(-1)**j)
    elif name=="mus_dread":
        for bar,root in enumerate([45,45,46,40,41,44]):
            tone(bar*6,root+12,.7,2.,-.23,True)
            for j,key in enumerate([64,65,60,59,63,57]):
                tone(bar*6+[.24,.95,2.7,3.2,4.65,5.42][j],key+(bar%2)*3,.16+.14*(j%3==0),.54,.22*(-1)**j)
            tone(bar*6+2.25,root+25,.37,1.7,.18,True)
    else:
        for bar,root in enumerate([45,45,46,45,39,40,46,44]):
            for j,interval in enumerate([0,12,7,12,3,7,0,15]):
                tone(2*bar+.25*j,root+interval,.45 if j in [0,3,6] else .18,.19,.12*(-1)**j)
            tone(2*bar+.35,root+24,.31,.91,-.16,True)
    voices/=np.sqrt(np.mean(voices**2))
    mix=.64*bed+voices
    write_ogg(name,np.tanh(mix*.31).ravel(),2)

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
