// C++20 | HTML2Video (iOS arm64) | iOS 14.0+ | WKWebView Deterministic Virtual Clock
#pragma once

namespace rebase::html2video {

// Injected at DocumentStart when deterministic frame-by-frame capture is active.
// Intercepts performance.now, Date.now, requestAnimationFrame, setTimeout, setInterval,
// CSS/Web Animations API (document.getAnimations), SVG SMIL animations, HTMLMediaElement,
// and drives exact per-frame scrolling so exported MP4 videos have 0 frame drops.
inline constexpr const char* kDeterministicClockBootstrapJS = R"JS(
(function() {
  if (window.__REBASE_DETERMINISTIC_INSTALLED__) return;
  window.__REBASE_DETERMINISTIC_INSTALLED__ = true;

  var virtualNow = 0;
  var baseEpoch = Date.now();
  var nextRafId = 1;
  var rafQueue = [];
  var nextTimerId = 1;
  var timers = new Map();

  var OrigDate = window.Date;
  function VirtualDate() {
    if (arguments.length === 0) {
      return new OrigDate(baseEpoch + virtualNow);
    }
    var args = Array.prototype.slice.call(arguments);
    return new (Function.prototype.bind.apply(OrigDate, [null].concat(args)))();
  }
  VirtualDate.prototype = OrigDate.prototype;
  VirtualDate.now = function() { return Math.floor(baseEpoch + virtualNow); };
  VirtualDate.parse = OrigDate.parse;
  VirtualDate.UTC = OrigDate.UTC;
  try { window.Date = VirtualDate; } catch (e) {}

  if (window.performance) {
    try {
      Object.defineProperty(window.performance, 'now', {
        configurable: true,
        writable: true,
        value: function() { return virtualNow; }
      });
    } catch (e) {
      window.performance.now = function() { return virtualNow; };
    }
  }

  window.requestAnimationFrame = function(cb) {
    var id = nextRafId++;
    if (typeof cb === 'function') {
      rafQueue.push({ id: id, cb: cb });
    }
    return id;
  };

  window.cancelAnimationFrame = function(id) {
    for (var i = 0; i < rafQueue.length; i++) {
      if (rafQueue[i].id === id) {
        rafQueue.splice(i, 1);
        break;
      }
    }
  };

  window.setTimeout = function(fn, delay) {
    var id = nextTimerId++;
    var d = Math.max(0, Number(delay) || 0);
    var extraArgs = Array.prototype.slice.call(arguments, 2);
    timers.set(id, {
      id: id,
      fn: fn,
      due: virtualNow + d,
      interval: -1,
      args: extraArgs
    });
    return id;
  };

  window.clearTimeout = function(id) {
    timers.delete(Number(id));
  };

  window.setInterval = function(fn, delay) {
    var id = nextTimerId++;
    var d = Math.max(4, Number(delay) || 4);
    var extraArgs = Array.prototype.slice.call(arguments, 2);
    timers.set(id, {
      id: id,
      fn: fn,
      due: virtualNow + d,
      interval: d,
      args: extraArgs
    });
    return id;
  };

  window.clearInterval = function(id) {
    timers.delete(Number(id));
  };

  function syncDomAnimations(ms) {
    var animCount = 0;
    if (document.getAnimations) {
      try {
        var anims = document.getAnimations({ subtree: true });
        animCount = anims.length;
        for (var i = 0; i < anims.length; i++) {
          var a = anims[i];
          if (typeof a.__rebaseBirthMs !== 'number') {
            a.__rebaseBirthMs = virtualNow;
          }
          try { a.pause(); } catch (e) {}
          try { a.currentTime = Math.max(0, ms - a.__rebaseBirthMs); } catch (e) {}
        }
      } catch (e) {}
    }

    var svgs = document.querySelectorAll ? document.querySelectorAll('svg') : [];
    for (var s = 0; s < svgs.length; s++) {
      try {
        if (svgs[s].pauseAnimations) svgs[s].pauseAnimations();
        if (svgs[s].setCurrentTime) svgs[s].setCurrentTime(ms / 1000.0);
      } catch (e) {}
    }

    var medias = document.querySelectorAll ? document.querySelectorAll('video, audio') : [];
    for (var m = 0; m < medias.length; m++) {
      try {
        medias[m].pause();
        if (medias[m].duration && isFinite(medias[m].duration)) {
          medias[m].currentTime = (ms / 1000.0) % medias[m].duration;
        } else {
          medias[m].currentTime = ms / 1000.0;
        }
      } catch (e) {}
    }
    return animCount;
  }

  function stepTimersUpTo(limitMs) {
    var safety = 0;
    while (safety < 400) {
      var earliest = null;
      timers.forEach(function(t) {
        if (t.due <= limitMs) {
          if (!earliest || t.due < earliest.due || (t.due === earliest.due && t.id < earliest.id)) {
            earliest = t;
          }
        }
      });
      if (!earliest) break;
      safety++;
      virtualNow = earliest.due;
      if (earliest.interval > 0) {
        earliest.due += earliest.interval;
      } else {
        timers.delete(earliest.id);
      }
      try {
        if (typeof earliest.fn === 'function') {
          earliest.fn.apply(window, earliest.args);
        }
      } catch (e) {}
    }
  }

  function fireRafBatch(ms) {
    var batch = rafQueue.slice(0);
    rafQueue.length = 0;
    for (var i = 0; i < batch.length; i++) {
      try { batch[i].cb(ms); } catch (e) {}
    }
  }

  window.__rebaseStepTo = function(targetMs, scrollRatio, applyScroll) {
    targetMs = Math.max(0, Number(targetMs) || 0);
    if (targetMs === 0 && virtualNow === 0) {
      stepTimersUpTo(0);
      fireRafBatch(0);
    } else {
      while (virtualNow + 16.67 < targetMs) {
        var mid = virtualNow + 16.67;
        stepTimersUpTo(mid);
        virtualNow = mid;
        fireRafBatch(mid);
      }
      stepTimersUpTo(targetMs);
      virtualNow = targetMs;
      fireRafBatch(targetMs);
    }

    var anims = syncDomAnimations(targetMs);

    var docEl = document.documentElement;
    var body = document.body;
    var scrollH = Math.max(
      docEl ? docEl.scrollHeight : 0,
      body ? body.scrollHeight : 0
    );
    var viewH = window.innerHeight || (docEl ? docEl.clientHeight : 0) || 1;
    var maxScroll = Math.max(0, scrollH - viewH);
    var curScroll = 0;

    if (applyScroll && maxScroll > 0.5) {
      curScroll = Math.max(0, Math.min(maxScroll, scrollRatio * maxScroll));
      window.scrollTo(0, curScroll);
    }

    if (docEl) { void docEl.offsetHeight; }
    return JSON.stringify({
      ok: true,
      t: virtualNow,
      maxScroll: maxScroll,
      scrollY: curScroll,
      anims: anims
    });
  };
})();
)JS";

// Helper JS used in Live Real-Time mode when Auto-Scroll is enabled.
inline constexpr const char* kLiveScrollHelperJS = R"JS(
(function(ratio) {
  var docEl = document.documentElement;
  var body = document.body;
  var scrollH = Math.max(docEl ? docEl.scrollHeight : 0, body ? body.scrollHeight : 0);
  var viewH = window.innerHeight || (docEl ? docEl.clientHeight : 0) || 1;
  var maxScroll = Math.max(0, scrollH - viewH);
  if (maxScroll > 0.5) {
    window.scrollTo(0, Math.max(0, Math.min(maxScroll, ratio * maxScroll)));
  }
  return maxScroll;
})
)JS";

} // namespace rebase::html2video
