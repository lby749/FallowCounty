"""Render original engine starter, wheel textures and alert signals."""
from pathlib import Path
import numpy as np
import soundfile as sf
from scipy.signal import butter,sosfilt
out=Path(__file__).resolve().parents[1]/'assets/sfx'
sr=44100
rng=np.random.default_rng(624)
def clock(seconds): return np.arange(round(sr*seconds))/sr
def band(t,lo,hi):
    n=sosfilt(butter(3,[lo,hi],fs=sr,btype='bandpass',output='sos'),rng.standard_normal(t.shape))
    return n/n.std()
def render(name,x):
    x=np.tanh(.45*x/np.std(x))
    sf.write(out/(name+'.ogg'),x*.46,sr,format='OGG',subtype='VORBIS')
def osc(freq): return np.cumsum(freq)*2*np.pi/sr
def pulse(t,length): return np.clip(np.minimum(t,length-t)*90,0,1)
for gravel in (False,True):
    t=clock(6)
    roll=band(t,78,410)*.64+band(t,460,2500)*.27
    if gravel: roll+=.45*band(t,820,4200)*np.maximum(0,band(t,9,53))**2
    roll*=.95+.08*np.sin(2*np.pi*7*t)+.04*np.sin(2*np.pi*3*t)
    n=sr//8
    roll[n:2*n]=roll[n:2*n]*np.linspace(0,1,n)+roll[-n:]*np.linspace(1,0,n)
    render('gravel_loop' if gravel else 'asphalt_loop',roll[n:-n])
t=clock(.86)
phase=osc(65+17*np.sin(2*np.pi*7*t)+135*np.clip((t-.48)*4,0,1))
render('starter_0',(.6*np.sin(phase)+.34*np.sin(phase*2)+.24*band(t,380,2400))*(.67+.33*np.sin(t*44))*pulse(t,.86)*np.minimum(1,(.86-t)*4))
t=clock(1.44)
u=t%.72
phase=osc(760+310*np.minimum(u*6,1)+15*np.sin(t*90))
render('alarm_loop',(np.sin(phase)+.38*np.sin(phase*2)+.16*np.sin(phase*3))*pulse(u,.37))
t=clock(2.4)
phase=osc(615+510*(1-np.abs((t/.6)%2-1)))
render('house_alarm_loop',(np.sin(phase)+.35*np.sin(phase*2)+.18*np.sin(phase*1.013))*(.75+.25*np.cos(2*np.pi*t/.6))*pulse(t,2.4))
