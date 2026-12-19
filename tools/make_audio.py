"""Erzeugt alle Geräusche synthetisch (keine fremden Samples)."""
import numpy as np, wave
sr=32000; rng=np.random.default_rng(3)
def save(n,x,loop=False):
    x=np.asarray(x); x=x/np.abs(x).max()*.85
    w=wave.open(f'audio/{n}.wav','wb');w.setnchannels(1);w.setsampwidth(2);w.setframerate(sr);w.writeframes((x*32767).astype('<i2').tobytes())
def loopnoise(T,lo,hi):
    n=int(T*sr);f=np.fft.rfftfreq(n,1/sr);s=(rng.normal(size=len(f))+1j*rng.normal(size=len(f)))*((f>lo)&(f<hi))/np.maximum(f,50)**.5
    return np.fft.irfft(s,n)
T=1.;t=np.arange(int(T*sr))/sr
# Boxer-artiger Motor: Grundton 60 Hz mit Halbordnungen
e=sum(a*np.sin(2*np.pi*f*t+p) for f,a,p in [(30,.35,0),(60,.9,.4),(90,.75,1.1),(120,.55,2.),(150,.4,.3),(180,.5,1.7),(240,.3,.2),(270,.24,2.2),(360,.2,1.),(480,.12,.5),(600,.08,1.9)])
e=np.tanh(1.6*e)+.10*loopnoise(T,300,3000)/.02*.02/np.abs(loopnoise(T,300,3000)).max()
save('engine',e)
w=sum(a*np.sin(2*np.pi*f*t) for f,a in [(420,.5),(840,.35),(1260,.25),(1700,.15)])*(1+.2*np.sin(2*np.pi*24*t))
save('whine',w+.2*loopnoise(T,900,4000)/np.abs(loopnoise(T,900,4000)).max())
save('skid',loopnoise(T,700,3800)*(1+.35*np.sin(2*np.pi*37*t)))
t=np.arange(int(.16*sr))/sr
save('hit',(np.sin(2*np.pi*(190*t-340*t*t))+.7*rng.normal(size=len(t))*np.exp(-t*70))*np.exp(-t*32))
def beep(f,T):
    t=np.arange(int(T*sr))/sr;return (np.sin(2*np.pi*f*t)+.25*np.sin(4*np.pi*f*t))*np.minimum(1,t*200)*np.minimum(1,(T-t)*60)
save('light',beep(620,.17));save('go',beep(1240,.5));save('click',beep(900,.035))
save('lap',np.r_[beep(880,.09),beep(1320,.16)]);save('best',np.r_[beep(880,.09),beep(1175,.09),beep(1760,.25)])
