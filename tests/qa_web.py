"""Exercise the unmodified Godot Web release via a real local HTTP server.

Requires playwright + pillow and Chromium. The optional switch for a sandbox without
udev affects only physical gamepad enumeration, never the canvas/touch/game code.
"""
import argparse
import io
import json
import statistics
import threading
import time
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

from PIL import Image, ImageStat, ImageChops
from playwright.sync_api import sync_playwright


class QuietHTTP(SimpleHTTPRequestHandler):
    def log_message(self, *_):
        pass


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('export', type=Path)
    parser.add_argument('evidence', type=Path)
    parser.add_argument('--chromium', help='Chromium or Chrome headless shell binary')
    parser.add_argument('--software-gl', action='store_true')
    parser.add_argument('--no-device-gamepads', action='store_true')
    parser.add_argument('--mobile', action='store_true', help='Emulate a touch/mobile viewport at DPR 2, not a physical phone')
    parser.add_argument('--width', type=int, default=760)
    parser.add_argument('--height', type=int, default=428)
    opt = parser.parse_args()
    root = opt.export.resolve(); dest = opt.evidence.resolve(); dest.mkdir(exist_ok=True, parents=True)
    for suffix in ('html', 'js', 'wasm', 'pck', 'audio.worklet.js', 'audio.position.worklet.js'):
        assert (root / f'index.{suffix}').stat().st_size > 0, f'missing index.{suffix}'
    http = ThreadingHTTPServer(('127.0.0.1', 0), partial(QuietHTTP,directory=str(root)))
    threading.Thread(target=http.serve_forever,daemon=True).start()
    errors = []; messages = []
    try:
        with sync_playwright() as pw:
            flags = ['--disable-dev-shm-usage']
            if opt.software_gl:
                flags += ['--no-zygote', '--disable-gpu-sandbox', '--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader']
            browser = pw.chromium.launch(executable_path=opt.chromium, args=flags, headless=True)
            ctx = browser.new_context(viewport={'width':opt.width, 'height':opt.height}, has_touch=True, is_mobile=opt.mobile, device_scale_factor=2 if opt.mobile else 1)
            page = ctx.new_page(); page.set_default_timeout(120000)
            if opt.no_device_gamepads:
                page.add_init_script("""Object.defineProperty(navigator,'getGamepads',{value:()=>[]}); const listen=EventTarget.prototype.addEventListener; EventTarget.prototype.addEventListener=function(n,...args){if(n==='gamepadconnected'||n==='gamepaddisconnected')return; return listen.call(this,n,...args);};""")
            # Tap the existing audio graph passively. Keep the installation's normal output.
            page.add_init_script("""window.qaAnalyzers=[]; const cn=AudioNode.prototype.connect; AudioNode.prototype.connect=function(destination,...args){const result=cn.call(this,destination,...args); if(destination instanceof AudioDestinationNode){const a=this.context.createAnalyser();a.fftSize=1024;cn.call(this,a);window.qaAnalyzers.push(a);}return result;};""")
            page.on('pageerror', lambda e: errors.append(str(e)))
            def console(m):
                if m.type == 'error' or 'SCRIPT ERROR:' in m.text or 'SHADER ERROR:' in m.text: errors.append(m.text)
                if m.type == 'log': messages.append(m.text)
                print(f'browser {m.type}: {m.text}', flush=True)
            page.on('console', console)
            page.goto(f'http://127.0.0.1:{http.server_port}/', wait_until='commit')
            page.wait_for_function("!document.getElementById('status') && !!document.getElementById('canvas')")
            page.wait_for_timeout(400)
            def snap(name):
                raw=page.screenshot(path=str(dest / (name+'.png')),scale='css',timeout=120000)
                return Image.open(io.BytesIO(raw)).convert('RGB')
            def primary_pixels(img):
                # The primary pause button is the only broad flat foam-coloured rectangle.
                w,h=img.size; crop=img.crop((w//2-100,max(0,h//2-160),w//2+100,min(h,h//2+160)))
                return sum(n for n, rgb in (crop.getcolors(crop.width*crop.height) or []) if rgb==(186,211,197))
            # The HTML loader disappears before Godot has initialized the world.
            # Wait for an actual rendered frame, but fail if it never arrives.
            deadline = time.monotonic() + 60
            while True:
                beach = snap('01-beach')
                if min(ImageStat.Stat(beach).stddev) > 10:
                    break
                if errors or time.monotonic() >= deadline:
                    raise AssertionError(f'black or flat first paint; browser errors: {errors}')
                page.wait_for_timeout(1000)
            page.touchscreen.tap(opt.width-32,30)
            page.wait_for_timeout(240); pause=snap('02-pause')
            assert primary_pixels(pause)>2000 and primary_pixels(beach)<1500,'touch did not open the panel'
            # Locate the broad Continuar fill rather than assuming a fixed panel height.
            # The distance row sits immediately below it; the text alone must change.
            w,h=pause.size
            rows=[y for y in range(h) if pause.getpixel((w//2-75,y))==(186,211,197)
                  and pause.getpixel((w//2+75,y))==(186,211,197)]
            assert rows, 'cannot find the resume button'
            row_y=(rows[0]+rows[-1])//2+48
            count_box=(w//2-29,row_y-18,w//2+29,row_y+18)
            page.touchscreen.tap(w//2+76,row_y);page.wait_for_timeout(180)
            farther=snap('02a-camera-farther')
            assert ImageChops.difference(pause.crop(count_box),farther.crop(count_box)).getbbox(), 'distance label did not change'
            page.touchscreen.tap(w//2-76,row_y);page.wait_for_timeout(180)
            assert not ImageChops.difference(pause.crop(count_box),snap('02b-camera-closer').crop(count_box)).getbbox(), 'reverse tap did not restore distance'
            page.keyboard.press('Escape'); page.wait_for_timeout(220)
            assert primary_pixels(snap('03-resume'))<1500, 'Escape did not resume'
            if opt.mobile:
                # Simulate the CSS safe area; this is not a physical notch test.
                notch=page.add_style_tag(content=':root{--surf-safe-right:50px !important;--surf-safe-top:8px !important;}')
                page.set_viewport_size({'width':opt.width+2,'height':opt.height})
                page.wait_for_timeout(200)
                page.touchscreen.tap(opt.width-80,38); page.wait_for_timeout(200)
                assert primary_pixels(snap('03b-notch-pause'))>2000,'touch target did not move to safe area'
                page.keyboard.press('Escape'); notch.evaluate('(el)=>el.remove()')
                page.set_viewport_size({'width':opt.width,'height':opt.height}); page.wait_for_timeout(200)
            cdp=ctx.new_cdp_session(page)
            def touch(kind,x=0,y=0):
                points=[] if kind=='touchEnd' else [{'x':x,'y':y,'id':0}]
                cdp.send('Input.dispatchTouchEvent',{'type':kind,'touchPoints':points})
            touch('touchStart',opt.width*.45,opt.height*.70);touch('touchMove',opt.width*.45,opt.height*.36)
            page.wait_for_timeout(2500);snap('04-drag')
            rms=page.evaluate("""()=>Math.max(0,...qaAnalyzers.map(a=>{let p=new Float32Array(a.fftSize); a.getFloatTimeDomainData(p);return Math.sqrt(p.reduce((s,v)=>s+v*v,0)/p.length);}));""")
            touch('touchEnd')
            frame_times=page.evaluate("""()=>new Promise(resolve=>{let t=[],prev;function frame(v){if(prev!=null)t.push(v-prev);prev=v;if(t.length===18)resolve(t);else requestAnimationFrame(frame);}requestAnimationFrame(frame);});""")
            gpu=page.evaluate("""()=>{const c=document.getElementById('canvas'),gl=c.getContext('webgl2'),i=gl.getExtension('WEBGL_debug_renderer_info');return {width:c.width,height:c.height,renderer:i?gl.getParameter(i.UNMASKED_RENDERER_WEBGL):gl.getParameter(gl.RENDERER)};}""")
            result={'browser':browser.version,'framebuffer':gpu,'rAF_samples':len(frame_times),'median_rAF_interval_ms':round(statistics.median(frame_times),2),'audio_rms_after_input':rms,'console':messages,'errors':errors,'physical_device':False,'touch_mobile_viewport':opt.mobile,'gamepads_suppressed_in_test':opt.no_device_gamepads}
            (dest/'report.json').write_text(json.dumps(result,ensure_ascii=False,indent=2))
            print(json.dumps(result,ensure_ascii=False),flush=True)
            assert not errors,'browser/Godot logged errors; see report.json'
            assert rms>0.00001,'no signal sampled in the game audio output after input'
            browser.close()
    finally:
        http.shutdown();http.server_close()


if __name__ == '__main__':
    main()
