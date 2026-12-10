# usage: genA.py base.conf out.conf C_dB wg_in tg_in [mbc 0/1] [reg 0/1]
import sys,math
src,out,C,wg,tg=sys.argv[1],sys.argv[2],float(sys.argv[3]),float(sys.argv[4]),float(sys.argv[5])
use_mbc=int(sys.argv[6]) if len(sys.argv)>6 else 1; use_reg=int(sys.argv[7]) if len(sys.argv)>7 else 1
s=open(src).read()
lin=lambda db:10**(db/20)
th_hi=[-32,-2,-2,-150,-240,-254,-252,-256,-266,-282,-298,-315,-331,-348,-357,-362,-382,-384,-388,-378]
groups=[(0,3),(3,5),(5,8),(8,10),(10,13),(13,15),(15,18),(18,20)]
reg_th=[]
for a,b in groups:
    p=sum(10**(t/16/10) for t in th_hi[a:b]); reg_th.append(min(1.0,lin(10*math.log10(p)+C)))
sf=[277.04,554.67,1163.49,1948.85,4192.85,6435.65,12493.75]
mbc=[(-313,27590,486,100),(-337,30835,486,199),(-340,27590,176,250),(-346,27584,155,250)]
nodes=""
if use_mbc:
    nodes+=f'''
          # Dolby vlldp multiband compressor, music profile, 1/16 dB units:
          # al = band_group[1]/16 dB (-19.6..-21.6 dB), cr = [2]/10000,
          # attack = [3]/10 ms, release = [4] ms (time units inferred). RMS detect,
          # L/R detectors linked (Max). Pulls the +6 dB volmax back down on loud
          # passages only -> denser, Windows-like loudness.
          {{ type = lv2 name = mbc plugin = "http://lsp-plug.in/plugins/lv2/mb_compressor_stereo"
            control = {{
              "cbe_1" = 1 "cbe_2" = 1 "cbe_3" = 1 "cbe_4" = 0 "cbe_5" = 0 "cbe_6" = 0 "cbe_7" = 0
              "sf_1" = 277.04 "sf_2" = 1163.49 "sf_3" = 6435.65
              "envb" = 0  # LSP default 1 = Pink BT sidechain tilt: over-compresses treble
'''
    for i,(al,cr,at,rt) in enumerate(mbc):
        nodes+=f'              "al_{i}" = {lin(al/16):.6f} "cr_{i}" = {cr/1e4:.4f} "at_{i}" = {at/10:.1f} "rt_{i}" = {rt:.1f} "scm_{i}" = 1 "sscs_{i}" = 5\n'
    nodes+='            }\n          }\n'
if use_reg:
    nodes+=f'''
          # Dolby vlldp speaker regulator, music profile threshold_high in 1/16 dB,
          # 20 bands power-summed into 8 LSP bands, +{C:g} dB peak/RMS crest offset
          # (LSP limits peaks, Dolby regulates band level). Per-band ALR off.
          {{ type = lv2 name = reg plugin = "http://lsp-plug.in/plugins/lv2/mb_limiter_stereo"
            control = {{
              "se_1" = 1 "se_2" = 1 "se_3" = 1 "se_4" = 1 "se_5" = 1 "se_6" = 1 "se_7" = 1
              {" ".join(f'"sf_{i+1}" = {f}' for i,f in enumerate(sf))}
              {" ".join(f'"th_{i+1}" = {t:.5f}' for i,t in enumerate(reg_th))}
              {" ".join(f'"alr_{i+1}" = 0 "gb_{i+1}" = 0' for i in range(8))} "gb" = 0
            }}
          }}
'''
s=s.replace("          { type   = lv2\n            name   = lim_woofer",nodes+"          { type   = lv2\n            name   = lim_woofer",1)
chain=["aop"]+(["mbc"] if use_mbc else [])+(["reg"] if use_reg else [])
for side in "lr":
    old=f'{{ output = "aop:out_{side}" input = "hp0_{side}:In" }}'
    new=" ".join(f'{{ output = "{a}:out_{side}" input = "{b}:in_{side}" }}' for a,b in zip(chain,chain[1:]))
    new+=f' {{ output = "{chain[-1]}:out_{side}" input = "hp0_{side}:In" }}'
    assert old in s; s=s.replace(old,new)
a=s.index('name   = lim_woofer'); s=s[:a]+s[a:].replace('"g_in"  = 1.0000',f'"g_in"  = {wg:.4f}',1)
a=s.index('name   = lim_tweeter'); s=s[:a]+s[a:].replace('"g_in"  = 1.0000',f'"g_in"  = {tg:.4f}',1)
open(out,'w').write(s)
print("reg th dB:",[round(20*math.log10(t),1) for t in reg_th])
