# pink noise (Voss-McCartney-ish via Paul Kellet filter), 8 s stereo, -18 dBFS RMS, s16 wav
import random,struct,wave,math
import sys
LV=float(sys.argv[1]);fs=48000;n=fs*6;random.seed(1)
def pink():
    b=[0]*7;out=[]
    for i in range(n):
        w=random.uniform(-1,1)
        b[0]=0.99886*b[0]+w*0.0555179;b[1]=0.99332*b[1]+w*0.0750759;b[2]=0.96900*b[2]+w*0.1538520
        b[3]=0.86650*b[3]+w*0.3104856;b[4]=0.55000*b[4]+w*0.5329522;b[5]=-0.7616*b[5]-w*0.0168980
        out.append(b[0]+b[1]+b[2]+b[3]+b[4]+b[5]+b[6]+w*0.5362);b[6]=w*0.115926
    return out
L,R=pink(),pink()
rms=math.sqrt(sum(x*x for x in L)/n);k=10**(LV/20)/rms
w=wave.open(f"pink{int(-LV)}.wav","wb");w.setnchannels(2);w.setsampwidth(2);w.setframerate(fs)
w.writeframes(b''.join(struct.pack('<hh',max(-32767,min(32767,int(l*k*32767))),max(-32767,min(32767,int(r*k*32767)))) for l,r in zip(L,R)));w.close()
