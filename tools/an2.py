import sys,math
sys.argv=[sys.argv[0]]+sys.argv[1:]
exec(open('an.py').read().split('for v in')[0])
FREQS=(200,280,400,1000)
for v in sys.argv[1:]:
    c=load(f't-{v}.wav'); w=c[0]; t=c[2]
    # find onset: first sample above 1e-3
    s0=next(i for i,a in enumerate(w) if abs(a)>1e-3)
    row=[]
    for k,f in enumerate(FREQS):
        a=s0+k*96000+48000; b=a+38000
        pw=max(abs(x) for x in w[a:b]); pt=max(abs(x) for x in t[a:b])
        row.append(f"{f}Hz W{20*math.log10(pw+1e-9):6.1f} T{20*math.log10(pt+1e-9):6.1f}")
    print(f"{v:6}",' | '.join(row))
