import re,sys
src,out,table,volmax_db,gin=sys.argv[1],sys.argv[2],sys.argv[3],float(sys.argv[4]),float(sys.argv[5])
T={'16d4':[-18,80,68,-41,-50,-20,-74,-112,-113,-30,-72,-92,-96,-62,-58,-58,-6,11,8,-2],
   '12a4':[0,0,58,26,-37,-50,-27,0,11,24,29,32,-11,-26,-5,54,29,64,40,53]}[table]
s=open(src).read()
def rep(m):
    n=int(m.group(1)); g=10**(T[n]/16/20)
    return f'"g_{n}" = {g:.5f}'
a=s.index('name   = aop'); b=s.index('}',s.index('control = {',a))
blk=re.sub(r'"g_(\d+)" = [0-9.]+(  # identity)?',rep,s[a:b])
blk=blk.rstrip()+f'\n              # Dolby volmax-boost (1/16 dB units: 96 = +6 dB) as AOP output gain\n              "g_out" = {10**(volmax_db/20):.5f}\n            '
s=s[:a]+blk+s[b:]
s=re.sub(r'"g_in"  = [0-9.]+',f'"g_in"  = {gin:.4f}',s)
hdr=f"""# VARIANT: Dolby units corrected (2026-12-10). The DAX3 XML stores level values in
# 1/16 dB (Dolby DAP convention: noise-gate -1440 = -90 dB, leveler target -320 =
# -20 dB, regulator window -192 = -12 dB) -- not 0.01 dB as first ported. AOP table
# {table.upper()} now at full strength (g = 10^(v/16/20)), plus the volmax-boost
# (96/16 = +6 dB) the port omitted. Limiter g_in = {gin}.
"""
open(out,'w').write(hdr+s)
