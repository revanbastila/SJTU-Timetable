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
      const at = i => (cells[i]?.innerText || cells[i]?.textContent || '').trim().slice(0,256);
      if (!at(h.name)) continue;
      results.push({name:at(h.name),code:at(h.code),date:at(h.date),
        time:h.time >= 0 ? at(h.time) : h.start >= 0 && h.end >= 0
          ? [at(h.start),at(h.end)].join('–') : '',
        location:[at(h.campus),at(h.location)].filter(Boolean).join(' '),seat:at(h.seat)});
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
    return {kind:'page', rows:results.slice(0,300), next:!!next};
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

const graduateExamTableScript =
    'JSON.stringify(($graduateExamProbe)().rows || [])';

String graduateExamSyncScript(int request, {bool next = false}) => '''
  (() => {
    const result = ($graduateExamProbe)({navigate:true, action:'${next ? 'next' : ''}'});
    GraduateExamBridge.postMessage(JSON.stringify({request:$request, ...result}));
  })()
''';
