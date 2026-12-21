"""Mar de Fondo: self-contained, periodic slope and aeration data, not imagery."""
from pathlib import Path
import numpy as np
from PIL import Image

N = 256
rng = np.random.default_rng(809301)
v, u = np.mgrid[:N, :N] / N
tau = np.pi * 2
wave_u = u + .033*np.sin(tau*(3*v-2*u+.13)) + .014*np.sin(tau*(5*u+6*v))
wave_v = v + .048*np.sin(tau*(2*u+3*v)) + .026*np.sin(tau*(4*v-u+.41))
# Author a toroidal random height texture; there are no spectral/simulation
# assets or FFTs at runtime. Overlapping windward and crosswind packets are
# broad enough that no single standing stripe dominates a low camera angle.
kx = np.fft.rfftfreq(N, d=1./N)[None, :]
kz = np.fft.fftfreq(N, d=1./N)[:, None]
radius = np.hypot(kx/.88, kz/1.26)
long_packets = np.exp(-.5*((radius-8.5)/3.2)**2)
capillary_packets = np.exp(-.5*((radius-20.)/7.8)**2)
overtone = np.exp(-.5*((radius-41.)/9.5)**2)
angular = .82+.18*np.cos(2.*np.arctan2(kz, kx+.1)+.72)
shape = angular*(long_packets+.21*capillary_packets+.031*overtone)
height = np.fft.irfft2(np.fft.rfft2(rng.normal(size=(N,N)))*shape,s=(N,N),axes=(0,1))
dx = np.roll(height, -1, 1) - np.roll(height, 1, 1)
dz = np.roll(height, -1, 0) - np.roll(height, 1, 0)

def cells(count, x, y):
    shift = rng.uniform(.14,.86,(count,count,2))
    x, y = count*x, count*y
    px, py = np.floor(x).astype('int32'), np.floor(y).astype('int32')
    first = np.full(x.shape, 4.)
    second = first.copy()
    for j in range(-1,2):
        for i in range(-1,2):
            a, b = px+i, py+j
            q = shift[b % count, a % count]
            d = (a+q[:,:,0]-x)**2+(b+q[:,:,1]-y)**2
            second = np.minimum(second,np.maximum(first,d))
            first = np.minimum(first,d)
    return np.sqrt(second)-np.sqrt(first)

veins = cells(11, wave_u + .018*np.sin(tau*wave_v*5), wave_v)
bubble = cells(27, wave_v+.01*np.sin(tau*wave_u*3), -wave_u)
rafts = np.clip(.51 + .19*np.sin(tau*(2*u-3*v+.13)) +
                .12*np.sin(tau*(7*u+6*v+.33)) + .10*np.sin(tau*(11*u-2*v+.47)), 0, 1)
wet_lace = np.maximum(.86*np.exp(-22*veins),np.exp(-30*bubble)*(.23+.44*rafts))
atlas = np.stack((.5+.45*np.tanh(-dx/(1.62*dx.std())),
                  .5+.45*np.tanh(-dz/(1.56*dz.std())), wet_lace, rafts),axis=-1)
Image.fromarray(np.uint8(np.round(atlas*255))).save(Path(__file__).resolve().parents[1]/"sea_grain.png",optimize=True)
