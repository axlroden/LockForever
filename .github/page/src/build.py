import subprocess,sys,os,pathlib,shutil
from PIL import Image
CH=r"C:\Program Files\Google\Chrome\Application\chrome.exe"; here=pathlib.Path(__file__).parent.resolve()
SC=dict(banner=(300,4,15),panel=(270,15.5,15),styles=(420,0,1),wrack=(300,7.4,15),procs=(250,9,15),debuffs=(250,9,10),summon=(640,14,12),menu=(420,0,1))
def shoot(s,a,b,fps,H,out):
    subprocess.run([CH,"--headless=new","--disable-gpu","--hide-scrollbars","--allow-file-access-from-files",f"--user-data-dir={here/'prof'}","--force-device-scale-factor=1","--virtual-time-budget=4000",f"--window-size=960,{H*(b-a)}",f"--screenshot={out}",f"{(here/'page.html').as_uri()}?s={s}&a={a}&b={b}&fps={fps}"],check=True,capture_output=True)
def test(s,ts):
    H,T,fps=SC[s]; ims=[]
    for i in ts:
        f=int(i*fps); shoot(s,f,f+1,fps,H,here/"o.png"); ims.append(Image.open(here/"o.png").convert("RGB").crop((0,0,960,H)))
    W=Image.new("RGB",(960,H*len(ims)));[W.paste(m,(0,H*i)) for i,m in enumerate(ims)]; W.save(here/f"t_{s}.png")
def full(s):
    H,T,fps=SC[s]; n=max(1,round(T*fps)); d=here/"fr"; shutil.rmtree(d,ignore_errors=True); d.mkdir(); per=max(1,8000//H); out=here/"out"; out.mkdir(exist_ok=True)
    for a in range(0,n,per):
        b=min(n,a+per); shoot(s,a,b,fps,H,here/"o.png"); im=Image.open(here/"o.png").convert("RGB"); assert im.size==(960,H*(b-a)),im.size
        for i in range(b-a): im.crop((0,H*i,960,H*(i+1))).resize((840,round(H*.875)),Image.LANCZOS).save(d/f"{a+i:04d}.png")
    if n==1: shutil.copy(d/"0000.png",out/f"{s}.png")
    else: subprocess.run(["ffmpeg","-y","-v","error","-framerate",str(fps),"-i",str(d/"%04d.png"),"-filter_complex","split[a][b];[a]palettegen=max_colors=256:stats_mode=full[p];[b][p]paletteuse=dither=none:diff_mode=rectangle","-loop","0",str(out/f"{s}.gif")],check=True)
    for f in out.glob(s+".*"): print(f.name,n,"frames",f.stat().st_size//1024,"KB")
if sys.argv[1]=="test": test(sys.argv[2],[float(v) for v in sys.argv[3:]])
else: [full(s) for s in (sys.argv[2:] or SC)]
