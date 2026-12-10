# genBL2.py base.conf out.conf split th_db rt_ms
import sys
src,out,sf,th,rt=sys.argv[1],sys.argv[2],float(sys.argv[3]),float(sys.argv[4]),float(sys.argv[5])
s=open(src).read()
node=f'''
          # Bass excursion limiter. The amps run +3 dB over the stock -3 dB kernel
          # cap (wsa_unlimit limit=87), which overdrove the woofers on low bass.
          # LR4 split at {sf:g} Hz; the bass half goes through a lookahead limiter
          # (th {th:g} dB re this point, lk 5 ms, rt {rt:g} ms), the upper half through
          # a matching 5 ms delay, then they are summed. Sits before the crossover.
          {{ type = lv2 name = blim plugin = "http://lsp-plug.in/plugins/lv2/limiter_stereo"
            control = {{ "alr" = 0 "boost" = 0 "g_in" = 1.0 "th" = {10**(th/20):.5f} "lk" = 5.0 "ovs" = 0 "at" = 5.0 "rt" = {rt:g} }} }}
'''
for d in "lr":
    node+=f'''          {{ type = builtin name = bsl0_{d} label = bq_lowpass  control = {{ "Freq" = {sf:g} "Q" = 0.7071 }} }}
          {{ type = builtin name = bsl1_{d} label = bq_lowpass  control = {{ "Freq" = {sf:g} "Q" = 0.7071 }} }}
          {{ type = builtin name = bsh0_{d} label = bq_highpass control = {{ "Freq" = {sf:g} "Q" = 0.7071 }} }}
          {{ type = builtin name = bsh1_{d} label = bq_highpass control = {{ "Freq" = {sf:g} "Q" = 0.7071 }} }}
          {{ type = builtin name = bsdl_{d} label = delay config = {{ "max-delay" = 0.05 }} control = {{ "Delay (s)" = 0.005 }} }}
          {{ type = builtin name = bsmx_{d} label = mixer control = {{ "Gain 1" = 1.0 "Gain 2" = 1.0 }} }}
'''
s=s.replace("          { type   = lv2\n            name   = lim_woofer",node+"          { type   = lv2\n            name   = lim_woofer",1)
for d in "lr":
    old=f'{{ output = "vbmx_{d}:Out" input = "hp0_{d}:In" }}'; assert old in s
    s=s.replace(old,f'{{ output = "vbmx_{d}:Out" input = "bsl0_{d}:In" }} {{ output = "vbmx_{d}:Out" input = "bsh0_{d}:In" }} '
      f'{{ output = "bsl0_{d}:Out" input = "bsl1_{d}:In" }} {{ output = "bsl1_{d}:Out" input = "blim:in_{d}" }} {{ output = "blim:out_{d}" input = "bsmx_{d}:In 1" }} '
      f'{{ output = "bsh0_{d}:Out" input = "bsh1_{d}:In" }} {{ output = "bsh1_{d}:Out" input = "bsdl_{d}:In" }} {{ output = "bsdl_{d}:Out" input = "bsmx_{d}:In 2" }} '
      f'{{ output = "bsmx_{d}:Out" input = "hp0_{d}:In" }}')
open(out,'w').write(s)
