/// Observe JSON already requested by the official exam app on this device.
const graduateExamCaptureScript = r'''
(() => {
  if (!/^\/gsapp\/sys\/wdksapp\//i.test(location.pathname) ||
      window.__graduateExamCapture) return;
  const snapshots = window.__graduateExamCapture = new Map();
  const normalize = key => key.toLowerCase().replace(/[^a-z0-9\u4e00-\u9fff]/g, '');
  const examRequest = raw => {
    try {
      const url = new URL(raw, location.href);
      return url.origin === location.origin && /\/wdksapp\//i.test(url.pathname);
    } catch (_) {
      return false;
    }
  };
  const getFields = row => {
    const fields = Object.fromEntries(Object.entries(row).map(([key,value]) => [normalize(key), value]));
    const pick = (...keys) => {
      for (const key of keys) {
        const value = fields[key];
        if ((typeof value === 'number' || typeof value === 'string') && String(value).trim())
          return String(value).trim().slice(0,256);
      }
      return '';
    };
    const name = pick('课程名称','考试课程名称','kcmc','kcmcdisplay','kcmcname','coursename');
    const date = pick('考试日期','ksrqdisplay','ksrq','examdate');
    const time = pick('考试时间','考试起止时间','kssjdisplay','kssj','examtime');
    const start = pick('考试开始时间','kskssj','kssjs','kssjstart','starttime');
    const end = pick('考试结束时间','ksjssj','jssjs','kssjend','endtime');
    if (!name || !(date || time || (start && end))) return null;
    const locationKeys = ['考试地点','考场','ksdddisplay','ksddmc','ksddname',
      'examlocationname','ksdd','kcmcdd','examlocation','jasmc','cdmc'];
    const locationLabels = locationKeys.flatMap(key => {
      const value = fields[key];
      if (typeof value === 'string') return [value.trim()];
      if (value && typeof value === 'object') {
        return [value.display, value.displayValue, value.label, value.name, value.text]
          .filter(label => typeof label === 'string').map(label => label.trim());
      }
      return [];
    }).filter(Boolean);
    const location = (locationLabels.find(label => /[\u3400-\u9fff]/.test(label)) ||
      locationLabels[0] || '').slice(0,256);
    return {name, date, time, start, end, code:pick('课程代码','kch','kcdm','coursecode'),
      location,
      seat:pick('座位号','zwh','seat')};
  };
  const keep = (raw, data) => {
    if (!examRequest(raw) || !data || typeof data !== 'object') return;
    const rows = [];
    let visited = 0;
    const visit = (value, depth) => {
      if (!value || typeof value !== 'object' || depth > 8 ||
          ++visited > 3000 || rows.length >= 300) return;
      if (!Array.isArray(value)) {
        const row = getFields(value);
        if (row) {
          rows.push(row);
          return;
        }
      }
      for (const child of Object.values(value).slice(0,300)) visit(child, depth+1);
    };
    visit(data,0);
    if (!rows.length) return;
    const key = new URL(raw,location.href).pathname;
    snapshots.set(key,rows);
    if (snapshots.size > 12) snapshots.delete(snapshots.keys().next().value);
  };
  if (typeof fetch === 'function') {
    const fetchPage = window.fetch;
    window.fetch = async function(...args) {
      const response = await fetchPage.apply(this,args);
      try {
        const url = response.url || args[0]?.url || args[0];
        if (response.ok && examRequest(url) &&
            /json/i.test(response.headers.get('content-type') || ''))
          response.clone().json().then(data => keep(url,data)).catch(() => {});
      } catch (_) {}
      return response;
    };
  }
  const requests = new WeakMap();
  const open = XMLHttpRequest.prototype.open;
  const send = XMLHttpRequest.prototype.send;
  XMLHttpRequest.prototype.open = function(method, url, ...args) {
    requests.set(this, url);
    return open.call(this, method, url, ...args);
  };
  XMLHttpRequest.prototype.send = function(...args) {
    if (examRequest(requests.get(this))) {
      this.addEventListener('load', () => {
        if (this.status < 200 || this.status >= 300) return;
        try {
          const url = this.responseURL || requests.get(this);
          if (this.responseType === 'json') keep(url,this.response);
          else if (this.responseText.length <= 2000000)
            keep(url,JSON.parse(this.responseText));
        } catch (_) {}
      }, {once:true});
    }
    return send.apply(this,args);
  };
})()
''';

/// Runs inside the school's authenticated page. Only exact menu labels are
/// activated. Read the rendered rows rather than relying on a private API.
const graduateExamProbe = r'''
({navigate = false, action = '', allowedHost = 'yjs.sjtu.edu.cn'} = {}) => {
  if (location.protocol !== 'https:' || location.hostname !== allowedHost)
    return {kind: 'waiting'};
  const visible = node => node.getClientRects().length > 0 &&
    node.ownerDocument.defaultView.getComputedStyle(node).visibility === 'visible';
  const label = node => (node.innerText || node.textContent || '').replace(/\s+/g, '');
  const isExamRoute = doc => /\/wdksapp\//.test(doc.location.pathname) &&
    /(?:^|\/)ksxxck(?:$|[?&/])/.test(doc.location.hash);
  const documents = [document];
  for (let i = 0; i < documents.length && i < 12; i++) {
    for (const frame of documents[i].querySelectorAll('iframe')) {
      if (!visible(frame)) continue;
      try {
        const child = frame.contentDocument;
        if (child?.location?.hostname === allowedHost && documents.length < 12)
          documents.push(child);
      } catch (_) {}
    }
  }
  const gridSelector = 'table,[role="grid"],[role="table"],.jqx-grid,.bh-datagrid';
  const rowSelector = 'tr,[role="row"],.jqx-grid-row,.bh-datagrid-row';
  const cellSelector = 'th,td,[role="columnheader"],[role="gridcell"],[role="cell"],' +
    '.jqx-grid-cell,.jqx-grid-column-header,.bh-datagrid-cell,.bh-datagrid-column-header';
  const captured = documents.flatMap(doc =>
    [...(doc.defaultView.__graduateExamCapture?.values() || [])].flat()).slice(0,300);
  const results = [];
  let recognized = false;
  let empty = false;
  let loading = false;
  const relevant = new Set();
  const heading = table => {
    const codes = ['name','date','time','start','end','code','location','campus','seat'];
    const rules = [/^(考试)?课程(名称|名)$/, /^考试(日[期程]|时间日期)$/,
      /^考试(时间|时间段|起止时间)$/, /^(考试)?开始时间$/, /^(考试)?结束时间$/,
      /^课程(代码|编号|号)$/, /^考试(地点|教室|考场)$|^考场(名称)?$/,
      /^(考试)?校区$/, /^(考试)?座位(号|编号)?$/];
    return Object.fromEntries(codes.map((key,i) =>
      [key,table.findIndex(name => rules[i].test(name))]));
  };
  const rowCells = node => [...node.children].filter(cell =>
    cell.matches(cellSelector));
  const hasFields = h => h.name >= 0 && (h.date >= 0 || h.time >= 0 ||
    (h.start >= 0 && h.end >= 0));
  const addRows = (rows,h,width) => {
    for (const row of rows) {
      const cells = rowCells(row);
      if (cells.length !== width || !visible(row)) continue;
      const at = (i, kind = '') => {
        const cell = cells[i];
        if (!cell) return '';
        const inner = (cell.innerText || cell.textContent || '').trim();
        const full = [cell, ...cell.querySelectorAll('[title],[data-value],[aria-label],time,[data-original-title]')]
          .flatMap(node => ['datetime','data-value','title','data-original-title','aria-label']
            .map(key => node.getAttribute(key)?.trim())).filter(Boolean);
        if (kind === 'location') {
          const readable = [inner,...full].find(text => /[\u3400-\u9fff]/.test(text));
          return (readable || inner || full[0] || '').slice(0,256);
        }
        // Some table cells render only the date and show the full interval
        // in a tooltip, or split the interval into separate child elements.
        const clockCount = text => (text.match(/\d{1,2}[:：]\d{2}/g) || []).length;
        const complete = [inner,...full].find(text => clockCount(text) >= 2);
        if (complete) {
          const hasDate = text => /20\d{2}[-./年]?\d{1,2}[-./月]?\d{1,2}/.test(text);
          if (kind === 'date' && !hasDate(complete) && hasDate(inner))
            return (inner + ' ' + complete).slice(0,256);
          return complete.slice(0,256);
        }
        return (full.find(text => clockCount(text) > clockCount(inner)) || inner || full[0] || '')
          .slice(0,256);
      };
      if (!at(h.name)) continue;
      results.push({name:at(h.name),code:at(h.code),date:at(h.date,'date'),
        time:at(h.time),start:at(h.start),end:at(h.end),
        location:[at(h.campus),at(h.location,'location')].filter(Boolean).join(' '),seat:at(h.seat)});
      if (results.length >= 300) return;
    }
  };
  for (const doc of documents) {
    for (const grid of doc.querySelectorAll(gridSelector)) {
      if (!visible(grid)) continue;
      const rows = [...grid.querySelectorAll(rowSelector)]
        .filter(row => row.closest(gridSelector) === grid);
      let found = false;
      for (let i = 0; i < rows.length; i++) {
        const cells = rowCells(rows[i]);
        const h = heading(cells.map(label));
        if (!hasFields(h)) continue;
        recognized = found = true;
        addRows(rows.slice(i+1),h,cells.length);
        break;
      }
      if (!found && grid.matches('.jqx-grid,.bh-datagrid')) {
        const cells = [...grid.querySelectorAll('.jqx-grid-column-header,.bh-datagrid-column-header')];
        const h = heading(cells.map(label));
        if (hasFields(h)) {
          recognized = found = true;
          const jqxRows = [...new Set([...grid.querySelectorAll('.jqx-grid-cell,.bh-datagrid-cell')]
            .map(cell => cell.parentElement))];
          addRows(jqxRows,h,cells.length);
        }
      }
      if (found) relevant.add(doc);
    }
    const text = (doc.body?.innerText || doc.body?.textContent || '').replace(/\s+/g,'');
    const examPage = isExamRoute(doc) || relevant.has(doc) || /我的考试/.test(doc.title || '') ||
      (/我的考试/.test(text) && /(?:考试日期|考试地点|暂无考试安排|暂无考试信息)/.test(text));
    if (examPage) {
      const examEmpty = /暂无考试(?:安排|信息|数据)?|没有考试(?:安排|信息)?|未查询到考试/.test(text);
      const gridEmpty = found => found && /暂无(?:相关)?数据|没有(?:查询到数据|可显示的数据)|未查询到相关数据|Nodatatodisplay/i.test(text);
      empty ||= examEmpty || gridEmpty(relevant.has(doc));
      loading ||= [...doc.querySelectorAll('[aria-busy="true"],.jqx-grid-load,.el-loading-mask,.ant-spin-spinning')]
        .some(visible);
    }
  }
  const control = (docs, pattern) => {
    for (const doc of docs) {
      for (const node of doc.querySelectorAll('a,button,[role="button"],[role="menuitem"],li,span,div')) {
        if (!visible(node) || node.children.length > 5) continue;
        const name = [label(node),node.getAttribute('aria-label'),node.title,node.getAttribute('data-original-title')]
          .filter(Boolean).find(value => pattern.test(value));
        if (!name) continue;
        const target = node.closest('a,button,[role="button"],[role="menuitem"]') || node;
        if (target.disabled || target.getAttribute('aria-disabled') === 'true' ||
            target.closest('[disabled],[aria-disabled="true"],.disabled,.jqx-fill-state-disabled,.is-disabled,.ant-pagination-disabled'))
          continue;
        return target;
      }
    }
    return null;
  };
  const click = node => {
    if (node.tagName === 'A' && node.href && !node.href.startsWith('javascript:')) {
      const url = new URL(node.href, node.ownerDocument.location.href);
      if (url.protocol !== 'https:' || url.hostname !== allowedHost) return false;
      if (node.target === '_blank') node.target = '_self';
    }
    node.click();
    return true;
  };
  if (documents.some(doc => [...doc.querySelectorAll('input[type="password"]')]
      .some(visible))) return {kind:'verification'};
  if (loading) return {kind:'waiting'};
  if (results.length || (recognized && empty) || (empty && (isExamRoute(document) || /我的考试/.test(document.title)))) {
    const next = control([...relevant], /^(下一页|Next|NextPage|›|»|>)$/i);
    if (action === 'next') return {kind: next && click(next) ? 'navigated' : 'waiting'};
    return {kind:'page', rows:results.slice(0,300), captured, next:!!next};
  }
  if (captured.length && isExamRoute(document) && action !== 'next') {
    return {kind:'page', rows:captured, source:'capture', next:false};
  }
  if (navigate && !recognized) {
    const login = control(documents,/^(jAccount登录|使用jAccount登录|统一身份认证登录|登录)$/i);
    if (login && !control(documents,/^(培养|培养管理|我的考试)$/))
      return {kind:'login'};
    const state = window.__graduateExamNavigation ||= {};
    const now = Date.now();
    const exam = control(documents,/^(我的考试|学生考试查询)$/);
    if (exam && (!state.exam || now-state.exam > 5000)) {
      state.exam = now;
      if (click(exam)) return {kind:'navigated'};
    }
    const training = control(documents,/^(培养|培养管理)$/);
    if (training && !state.training) {
      state.training = now;
      if (click(training)) return {kind:'navigated'};
    }
  }
  return {kind:'waiting', recognized};
}
''';

String graduateExamSyncScript(int request, {bool next = false}) => '''
  (() => {
    const result = ($graduateExamProbe)({navigate:true, action:'${next ? 'next' : ''}'});
    GraduateExamBridge.postMessage(JSON.stringify({request:$request, ...result}));
  })()
''';
