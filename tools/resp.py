import cmath,math
class _N:
  pi=math.pi
  @staticmethod
  def sin(x): return math.sin(x)
  @staticmethod
  def cos(x): return math.cos(x)
np=_N()
fs=48000
def peq(f,f0,g,q):
    A=10**(g/40);w=2*np.pi*f0/fs;al=np.sin(w)/(2*q)
    b=[1+al*A,-2*np.cos(w),1-al*A];a=[1+al/A,-2*np.cos(w),1-al/A];return H(f,b,a)
def hp(f,f0,q=0.7071):
    w=2*np.pi*f0/fs;al=np.sin(w)/(2*q);c=np.cos(w)
    return H(f,[(1+c)/2,-(1+c),(1+c)/2],[1+al,-2*c,1-al])
def H(f,b,a):
    return [ (b[0]+b[1]*z+b[2]*z*z)/(a[0]+a[1]*z+a[2]*z*z) for z in [cmath.exp(-1j*2*math.pi*x/fs) for x in f]]
fc=[47,141,234,328,469,656,844,1031,1313,1688,2250,3000,3750,4688,5813,7125,9000,11250,13875,19688]
Q=[0.7553,1.2131,2.3511,2.8612,2.8692,3.3876,4.4052,4.5028,4.0264,3.6718,3.4157,3.8045,4.2929,4.2719,4.3203,3.9297,3.4217,3.1091,1.8870,0.4881]
t16=[-18,80,68,-41,-50,-20,-74,-112,-113,-30,-72,-92,-96,-62,-58,-58,-6,11,8,-2]
t12=[0,0,58,26,-37,-50,-27,0,11,24,29,32,-11,-26,-5,54,29,64,40,53]
f=[60,80,100,141,200,300,500,800,1000,1500,2500,4000,6000,10000,15000.]
def mul(*hs):
    r=[1]*len(f)
    for h in hs: r=[x*y for x,y in zip(r,h)]
    return r
def aop(t,scale):
    h=[1]*len(f)
    for c,q,g in zip(fc,Q,t): h=mul(h,peq(f,c,g*scale,q))
    return h
dolby=mul(peq(f,1450,4,4),peq(f,7900,-5,6),peq(f,495,-9.3,5),peq(f,380,-4,5),hp(f,135))
db=lambda h:[20*math.log10(abs(x)) for x in h]
print("Hz      "+"".join(f"{int(x):>7}" for x in f))
for name,h in [("now(12A4x0.01)",mul(dolby,aop(t12,0.01))),("12A4 1/16",mul(dolby,aop(t12,1/16))),("16D4 1/16",mul(dolby,aop(t16,1/16))),("16D4 1/16+6dB",mul(dolby,aop(t16,1/16),[2]*len(f)))]:
    print(f"{name:15}"+"".join(f"{v:7.1f}" for v in db(h)))
print("delta 16D4+6 vs now:"+"".join(f"{v:7.1f}" for v in [a-b for a,b in zip(db(mul(dolby,aop(t16,1/16),[2]*len(f))),db(mul(dolby,aop(t12,0.01))))]))
