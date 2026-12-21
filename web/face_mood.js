// BookVerse camera mood – runs entirely in this browser tab.
// Frames go from the camera to MediaPipe Face Landmarker (self-hosted, /mediapipe/) and only the
// 52 blendshape numbers are handed to the app, which turns them into a mood locally.
// No frame, landmark or score is uploaded, stored or logged. Usage logging is never enabled.
(function () {
  let landmarker = null, stream = null, video = null, timer = null, canvas = null, ctx = null;
  async function load() {
    if (landmarker) return landmarker;
    const { FilesetResolver, FaceLandmarker } = await import('/mediapipe/vision_bundle.mjs');
    const files = await FilesetResolver.forVisionTasks('/mediapipe/wasm');
    landmarker = await FaceLandmarker.createFromOptions(files, {
      baseOptions: { modelAssetPath: '/mediapipe/face_landmarker.task', delegate: 'CPU' },
      runningMode: 'VIDEO', numFaces: 1, outputFaceBlendshapes: true,
    });
    return landmarker;
  }
  async function start(onScores, onError, everyMs) {
    try {
      await stop();
      const lm = await load();
      stream = await navigator.mediaDevices.getUserMedia({ video: { facingMode: 'user', width: 320, height: 240 }, audio: false });
      video = document.createElement('video');
      video.muted = true; video.playsInline = true; video.srcObject = stream;
      video.style.cssText = 'position:fixed;width:1px;height:1px;opacity:0;pointer-events:none;left:-10px;top:-10px';
      document.body.appendChild(video);
      await video.play();
      timer = setInterval(() => {
        if (!video || video.readyState < 2) return;
        // draw into a small canvas first: works the same on every browser and keeps work low
        if (!canvas) { canvas = document.createElement('canvas'); ctx = canvas.getContext('2d', { willReadFrequently: true }); }
        canvas.width = video.videoWidth; canvas.height = video.videoHeight;
        ctx.drawImage(video, 0, 0);
        const r = lm.detectForVideo(canvas, performance.now());
        const bs = r.faceBlendshapes && r.faceBlendshapes[0];
        const out = {};
        if (bs) for (const c of bs.categories) out[c.categoryName] = c.score;
        onScores(JSON.stringify(bs ? out : null));
      }, Math.max(250, everyMs || 700));
      return true;
    } catch (e) {
      onError(String(e && e.name || e));
      await stop();
      return false;
    }
  }
  async function stop() {
    if (timer) clearInterval(timer); timer = null;
    if (stream) stream.getTracks().forEach((t) => t.stop()); stream = null;
    if (video) video.remove(); video = null;
    if (ctx && canvas) ctx.clearRect(0, 0, canvas.width, canvas.height);
  }
  window.bvFace = { start, stop, supported: () => !!(navigator.mediaDevices && navigator.mediaDevices.getUserMedia) };
})();
