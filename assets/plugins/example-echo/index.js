// 参考插件：不访问网络，只回显，用于验证宿主加载链路。
// 沙箱内可用：fetchText(url, opts) / config / log(msg)
function translate(text, ctx) {
  log('translate -> ' + ctx.to + ' scene=' + ctx.scene);
  return { text: (config.prefix || '') + text, detectedSource: null };
}
