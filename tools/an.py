import struct,math,sys
def load(p):
    d=open(p,'rb').read();i=12;fmt=None
    while i<len(d):
        cid=d[i:i+4];sz=struct.unpack('<I',d[i+4:i+8])[0]
        if cid==b'fmt ':fmt=struct.unpack('<HHIIHH',d[i+8:i+24])
        if cid==b'data':data=d[i+8:i+8+sz];break
        i+=8+sz+(sz&1)
    ch=fmt[1];n=len(data)//(4*ch);x=struct.unpack(f'<{n*ch}f',data[:n*ch*4])
    return [x[c::ch] for c in range(ch)]
for v in sys.argv[1:]:
  for l in (24,18,10,"bass"):
      c=load(f"out-{v}-{l}.wav")
      c=[s[48000:-24000] for s in c]  # skip edges
      def st(s):
          r=math.sqrt(sum(a*a for a in s)/len(s));p=max(abs(a) for a in s)
          return 20*math.log10(r+1e-12),20*math.log10(p+1e-12)
      S=[st(s) for s in c]
      # acoustic proxy: woofer + tweeter(-4 dB hw trim) power sum, L side
      w=10**(S[0][0]/10);t=10**((S[2][0]-4)/10)
      print(f"{v:7} in {l}: wooferL rms {S[0][0]:6.1f} pk {S[0][1]:5.1f} | tweeterL rms {S[2][0]:6.1f} pk {S[2][1]:5.1f} | total {10*math.log10(w+t):6.1f} dB")
