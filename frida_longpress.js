// Trace WhoIsCallingCC long-press / expand / tap timing on SpringBoard.
// Usage: frida -U SpringBoard -l frida_longpress.js

'use strict';

function ts() {
  return Date.now() / 1000;
}

const t0 = ts();
function log(msg) {
  console.log('[' + (ts() - t0).toFixed(3) + 's] ' + msg);
}

function tryHook(clsName, method, label) {
  try {
    const cls = ObjC.classes[clsName];
    if (!cls) {
      log('NO CLASS ' + clsName);
      return false;
    }
    if (!cls[method]) {
      log('NO METHOD ' + clsName + ' ' + method);
      return false;
    }
    Interceptor.attach(cls[method].implementation, {
      onEnter: function (args) {
        let extra = '';
        try {
          if (method.indexOf('willTransition') !== -1 || method.indexOf('didTransition') !== -1 || method.indexOf('setExpanded') !== -1) {
            extra = ' expanded=' + args[2];
          }
          if (method.indexOf('setSelected') !== -1) {
            extra = ' selected=' + args[2];
          }
        } catch (e) {}
        log('ENTER ' + (label || (clsName + ' ' + method)) + extra +
            ' self=' + (new ObjC.Object(args[0])).$className);
        this._t = ts();
      },
      onLeave: function (retval) {
        let r = '';
        try {
          if (method.indexOf('shouldBegin') !== -1) {
            r = ' => ' + retval;
          }
        } catch (e) {}
        const dt = ((ts() - this._t) * 1000).toFixed(1);
        log('LEAVE ' + (label || (clsName + ' ' + method)) + r + ' (' + dt + 'ms)');
      }
    });
    log('HOOKED ' + clsName + ' ' + method);
    return true;
  } catch (e) {
    log('HOOK FAIL ' + clsName + ' ' + method + ': ' + e);
    return false;
  }
}

function hookAllMatching(clsName, substr) {
  try {
    const cls = ObjC.classes[clsName];
    if (!cls) return;
    const methods = cls.$ownMethods.concat(cls.$methods || []);
    const seen = {};
    methods.forEach(function (m) {
      if (seen[m]) return;
      seen[m] = 1;
      const low = m.toLowerCase();
      if (substr.some(function (s) { return low.indexOf(s) !== -1; })) {
        tryHook(clsName, m, clsName + ' ' + m);
      }
    });
  } catch (e) {
    log('hookAll fail ' + clsName + ': ' + e);
  }
}

rpc.exports = {
  ping: function () { return 'ok'; }
};

if (!ObjC.available) {
  console.log('ObjC not available');
} else {
  log('ObjC ready — open CC and long-press WhoozItPro');

  // Our module
  tryHook('WhoIsCallingCCButtonVC', '- buttonTapped:forEvent:');
  tryHook('WhoIsCallingCCButtonVC', '- buttonLongPressed:forEvent:');
  tryHook('WhoIsCallingCCButtonVC', '- shouldBeginTransitionToExpandedContentModule');
  tryHook('WhoIsCallingCCButtonVC', '- willTransitionToExpandedContentMode:');
  tryHook('WhoIsCallingCCButtonVC', '- didTransitionToExpandedContentMode:');
  tryHook('WhoIsCallingCCButtonVC', '- setSelected:');
  tryHook('WhoIsCallingCCButtonVC', '- wic_openSearchCacheFromCC');
  tryHook('WhoIsCallingCCButtonVC', '- wic_applyVisualForEnabled:');
  tryHook('WhoIsCallingCCButtonVC', '- preferredExpandedContentHeight');

  // Superclass
  tryHook('CCUIButtonModuleViewController', '- buttonTapped:forEvent:');
  tryHook('CCUIButtonModuleViewController', '- buttonLongPressed:forEvent:');
  tryHook('CCUIButtonModuleViewController', '- setSelected:');
  tryHook('CCUIContentModuleContentViewController', '- shouldBeginTransitionToExpandedContentModule');
  tryHook('CCUIContentModuleContentViewController', '- willTransitionToExpandedContentMode:');

  // SBS open URL (freeze suspect)
  try {
    const SBS = Module.findExportByName(
      'SpringBoardServices',
      'SBSOpenSensitiveURLAndUnlock'
    );
    if (SBS) {
      Interceptor.attach(SBS, {
        onEnter: function (args) {
          try {
            const url = new ObjC.Object(args[0]);
            log('ENTER SBSOpenSensitiveURLAndUnlock url=' + url.toString() + ' unlock=' + args[1]);
          } catch (e) {
            log('ENTER SBSOpenSensitiveURLAndUnlock');
          }
          this._t = ts();
        },
        onLeave: function () {
          log('LEAVE SBSOpenSensitiveURLAndUnlock (' + ((ts() - this._t) * 1000).toFixed(1) + 'ms)');
        }
      });
      log('HOOKED SBSOpenSensitiveURLAndUnlock');
    } else {
      log('NO EXPORT SBSOpenSensitiveURLAndUnlock');
    }
  } catch (e) {
    log('SBS hook fail: ' + e);
  }

  // Broader scan on our class for unexpected selectors
  try {
    const c = ObjC.classes.WhoIsCallingCCButtonVC;
    if (c) {
      log('WhoIsCallingCCButtonVC ownMethods:\n  ' + c.$ownMethods.join('\n  '));
    } else {
      log('WhoIsCallingCCButtonVC not loaded yet — will retry');
      const iv = setInterval(function () {
        if (ObjC.classes.WhoIsCallingCCButtonVC) {
          clearInterval(iv);
          log('WhoIsCallingCCButtonVC appeared');
          tryHook('WhoIsCallingCCButtonVC', '- buttonTapped:forEvent:');
          tryHook('WhoIsCallingCCButtonVC', '- shouldBeginTransitionToExpandedContentModule');
          tryHook('WhoIsCallingCCButtonVC', '- willTransitionToExpandedContentMode:');
          tryHook('WhoIsCallingCCButtonVC', '- setSelected:');
          tryHook('WhoIsCallingCCButtonVC', '- wic_openSearchCacheFromCC');
          log('ownMethods:\n  ' + ObjC.classes.WhoIsCallingCCButtonVC.$ownMethods.join('\n  '));
        }
      }, 500);
    }
  } catch (e) {
    log('class list fail: ' + e);
  }
}
