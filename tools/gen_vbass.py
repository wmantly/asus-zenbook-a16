# genVB.py base.conf out.conf gain   -- psychoacoustic bass (virtual bass) ahead of hp0
import sys
src,out,G=sys.argv[1],sys.argv[2],float(sys.argv[3])
s=open(src).read()
nodes="\n          # Psychoacoustic bass: harmonics of the <150 Hz content, which the\n          # woofers cannot reproduce, regenerated at 150-450 Hz where they can.\n          # |x| = sqrt(x*x) (full-wave rectifier: 2f, 4f..., level tracks bass).\n"
for d in "lr":
    nodes+=f'''          {{ type = builtin name = vbl0_{d} label = bq_lowpass  control = {{ "Freq" = 150.0 "Q" = 0.7071 }} }}
          {{ type = builtin name = vbl1_{d} label = bq_lowpass  control = {{ "Freq" = 150.0 "Q" = 0.7071 }} }}
          {{ type = builtin name = vbsq_{d} label = mult }}
          {{ type = builtin name = vbrt_{d} label = sqrt }}
          {{ type = builtin name = vbdc_{d} label = dcblock }}
          {{ type = builtin name = vbh0_{d} label = bq_highpass control = {{ "Freq" = 150.0 "Q" = 0.7071 }} }}
          {{ type = builtin name = vbh1_{d} label = bq_highpass control = {{ "Freq" = 150.0 "Q" = 0.7071 }} }}
          {{ type = builtin name = vblp_{d} label = bq_lowpass  control = {{ "Freq" = 450.0 "Q" = 0.7071 }} }}
          {{ type = builtin name = vbmx_{d} label = mixer control = {{ "Gain 1" = 1.0 "Gain 2" = {G} }} }}
'''
s=s.replace("          { type   = lv2\n            name   = lim_woofer",nodes+"          { type   = lv2\n            name   = lim_woofer",1)
for d in "lr":
    old=f'{{ output = "mbc:out_{d}" input = "hp0_{d}:In" }}'
    assert old in s
    new=(f'{{ output = "mbc:out_{d}" input = "vbmx_{d}:In 1" }} {{ output = "mbc:out_{d}" input = "vbl0_{d}:In" }} '
         f'{{ output = "vbl0_{d}:Out" input = "vbl1_{d}:In" }} {{ output = "vbl1_{d}:Out" input = "vbsq_{d}:In 1" }} {{ output = "vbl1_{d}:Out" input = "vbsq_{d}:In 2" }} '
         f'{{ output = "vbsq_{d}:Out" input = "vbrt_{d}:In" }} {{ output = "vbrt_{d}:Out" input = "vbdc_{d}:In 1" }} {{ output = "vbdc_{d}:Out 1" input = "vbh0_{d}:In" }} '
         f'{{ output = "vbh0_{d}:Out" input = "vbh1_{d}:In" }} {{ output = "vbh1_{d}:Out" input = "vblp_{d}:In" }} {{ output = "vblp_{d}:Out" input = "vbmx_{d}:In 2" }} '
         f'{{ output = "vbmx_{d}:Out" input = "hp0_{d}:In" }}')
    s=s.replace(old,new)
open(out,'w').write(s)
