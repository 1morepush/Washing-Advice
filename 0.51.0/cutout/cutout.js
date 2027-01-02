// The browser half of making a cutout on the phone.
//
// lib/data/cutout/on_device_cutout_web.dart loads this file the first time a
// cutout is wanted, and calls the three functions on `window.waCutout`. The
// image maths between them is Dart (lib/data/cutout/mask_refine.dart); this
// file does only what a browser does best or alone: decode a photograph,
// run the segmentation model, and encode a PNG.
//
// The model is u2netp (server/app/services/images/models/u2netp.onnx, copied
// to models/ at build time), run by ONNX Runtime Web from ort/ (fetched at
// build time by tool/fetch_ort.sh, at a pinned version). Both are loaded only
// when the first cutout is made, so opening the app costs nothing extra. One
// thread: GitHub Pages cannot send the headers a threaded build needs.
(function () {
  'use strict';

  var sessionPromise = null;

  function loadScript(src) {
    return new Promise(function (resolve, reject) {
      var script = document.createElement('script');
      script.src = src;
      script.async = true;
      script.onload = function () { resolve(); };
      script.onerror = function () { reject(new Error('could not load ' + src)); };
      document.head.appendChild(script);
    });
  }

  function resolveUrl(path) {
    return new URL(path, document.baseURI).href;
  }

  function session() {
    if (!sessionPromise) {
      sessionPromise = (async function () {
        if (typeof window.ort === 'undefined') {
          await loadScript(resolveUrl('ort/ort.wasm.min.js'));
        }
        var ort = window.ort;
        ort.env.wasm.numThreads = 1;
        ort.env.wasm.proxy = false;
        ort.env.wasm.wasmPaths = resolveUrl('ort/');
        return ort.InferenceSession.create(resolveUrl('models/u2netp.onnx'), {
          executionProviders: ['wasm'],
          graphOptimizationLevel: 'all',
        });
      })();
      // A failure is not remembered: the next cutout may find the network back.
      sessionPromise.catch(function () { sessionPromise = null; });
    }
    return sessionPromise;
  }

  function context(width, height) {
    var canvas = document.createElement('canvas');
    canvas.width = width;
    canvas.height = height;
    var ctx = canvas.getContext('2d', { willReadFrequently: true });
    ctx.imageSmoothingEnabled = true;
    ctx.imageSmoothingQuality = 'high';
    return { canvas: canvas, ctx: ctx };
  }

  // The photograph at the cutout's size (longest edge at most maxEdge, never
  // upscaled) and at the model's side×side, both as RGBA bytes.
  async function decode(bytes, maxEdge, side) {
    var bitmap = await createImageBitmap(new Blob([bytes]), {
      imageOrientation: 'from-image',
    });
    try {
      var width = bitmap.width;
      var height = bitmap.height;
      var longest = Math.max(width, height);
      if (longest > maxEdge) {
        var scale = maxEdge / longest;
        width = Math.max(1, Math.round(width * scale));
        height = Math.max(1, Math.round(height * scale));
      }
      var full = context(width, height);
      full.ctx.drawImage(bitmap, 0, 0, width, height);
      var rgba = full.ctx.getImageData(0, 0, width, height).data;

      var small = context(side, side);
      small.ctx.drawImage(bitmap, 0, 0, side, side);
      var smallRgba = small.ctx.getImageData(0, 0, side, side).data;

      return {
        width: width,
        height: height,
        rgba: new Uint8Array(rgba.buffer),
        small: new Uint8Array(smallRgba.buffer),
      };
    } finally {
      bitmap.close();
    }
  }

  // The model's raw answer for a 1×3×side×side input: the first output's
  // first channel, side×side values.
  async function infer(input, side) {
    var s = await session();
    var feeds = {};
    feeds[s.inputNames[0]] = new window.ort.Tensor('float32', input, [1, 3, side, side]);
    var results = await s.run(feeds);
    var data = results[s.outputNames[0]].data;
    return new Float32Array(data.subarray(0, side * side));
  }

  async function encodePng(rgba, width, height) {
    var target = context(width, height);
    var image = new ImageData(new Uint8ClampedArray(rgba.buffer, rgba.byteOffset, rgba.length), width, height);
    target.ctx.putImageData(image, 0, 0);
    var blob = await new Promise(function (resolve, reject) {
      target.canvas.toBlob(function (b) {
        if (b) resolve(b); else reject(new Error('the PNG could not be made'));
      }, 'image/png');
    });
    return new Uint8Array(await blob.arrayBuffer());
  }

  window.waCutout = {
    decode: decode,
    infer: infer,
    encodePng: encodePng,
    supported: typeof WebAssembly === 'object' && typeof createImageBitmap === 'function',
  };
})();
