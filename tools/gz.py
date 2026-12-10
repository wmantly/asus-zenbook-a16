import sys,math
exec(open('an.py').read().split('for v in')[0])
def gz(x,f,fs=48000):
    w=2*math.pi*f/fs;c=2*math.cos(w);s1=s2=0
    for v in x: s=v+c*s1-s2; s2=s1; s1=s
    return 20*math.log10(math.sqrt(s1*s1+s2*s2-c*s1*s2)*2/len(x)+1e-12)
for v in sys.argv[1:]:
    c=load(f't-{v}.wav');w,t=c[0],c[2]
    s0=next(i for i,a in enumerate(w) if abs(a)>1e-4)
    out=[]
    for k,f in enumerate((200,280,400,1000)):
        a=s0+k*96000+48000;b=a+24000
        seg=t[a:b]; rms=20*math.log10(math.sqrt(sum(x*x for x in seg)/len(seg))+1e-12)
        out.append(f"{f}Hz tone {gz(seg,f):6.1f} rms {rms:6.1f}")
    print(v,' | '.join(out))
