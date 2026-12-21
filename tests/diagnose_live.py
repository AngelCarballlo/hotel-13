import json, time, io
from PIL import Image, ImageStat, ImageChops
from playwright.sync_api import sync_playwright
url="https://angelcarballlo.github.io/hotel-13/"
with sync_playwright() as p:
    browser=p.chromium.launch(executable_path="/usr/bin/google-chrome",headless=True,args=["--no-zygote","--disable-gpu-sandbox","--use-gl=angle","--use-angle=swiftshader","--enable-unsafe-swiftshader"])
    for mobile in (False,True):
        context=browser.new_context(viewport={"width":390 if mobile else 760,"height":844 if mobile else 428},has_touch=True,is_mobile=mobile,device_scale_factor=2 if mobile else 1)
        page=context.new_page()
        page.set_default_timeout(120000)
        errors=[]
        page.on("pageerror",lambda e: errors.append(str(e)))
        page.on("console",lambda msg: errors.append(msg.text) if msg.type=="error" or "SCRIPT ERROR:" in msg.text else None)
        page.goto(url,wait_until="domcontentloaded")
        build=page.request.get(url+"build-info.json")
        print("BUILD",build.status,build.text(), "mobile=",mobile,flush=True)
        page.wait_for_function("!document.getElementById('status') && !!document.getElementById('canvas')",timeout=120000)
        for i in range(60):
            img=Image.open(io.BytesIO(page.screenshot())).convert("RGB")
            if min(ImageStat.Stat(img).stddev)>10: break
            page.wait_for_timeout(1000)
        else: raise RuntimeError(f"No rendered image: {errors}")
        suffix="mobile" if mobile else "desktop"
        page.screenshot(path="evidence/"+suffix+"-start.png")
        print("INITIAL",suffix, "errors",json.dumps(errors),flush=True)
        w=390 if mobile else 760; h=844 if mobile else 428
        page.touchscreen.tap(w-32,30)
        page.wait_for_timeout(700)
        page.screenshot(path="evidence/"+suffix+"-pause.png")
        page.keyboard.press("Escape")
        page.wait_for_timeout(1000)
        page.screenshot(path="evidence/"+suffix+"-resume.png")
        cdp=context.new_cdp_session(page)
        cdp.send("Input.dispatchTouchEvent",{"type":"touchStart","touchPoints":[{"x":w*.45,"y":h*.7,"id":0}]})
        cdp.send("Input.dispatchTouchEvent",{"type":"touchMove","touchPoints":[{"x":w*.45,"y":h*.3,"id":0}]})
        page.wait_for_timeout(10000)
        cdp.send("Input.dispatchTouchEvent",{"type":"touchEnd","touchPoints":[]})
        page.screenshot(path="evidence/"+suffix+"-move.png")
        page.wait_for_timeout(10000)
        print("FINAL",suffix,"url",page.url,"errors",json.dumps(errors),flush=True)
        if errors: raise RuntimeError("Browser errors: "+str(errors))
        context.close()
    browser.close()
