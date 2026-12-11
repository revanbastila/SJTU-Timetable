/// Read only rendered table cells in the authenticated graduate platform.
const graduateExamTableScript = r'''
(() => {
  const results = [];
  const visible = node => node.getClientRects().length > 0 &&
    node.ownerDocument.defaultView.getComputedStyle(node).visibility !== 'hidden';
  const read = doc => {
    for (const table of doc.querySelectorAll('table,[role="grid"],[role="table"]')) {
      if (!visible(table)) continue;
      const rows = [...table.querySelectorAll('tr,[role="row"]')];
      const cells = row => [...row.querySelectorAll('th,td,[role="columnheader"],[role="gridcell"],[role="cell"]')]
        .map(cell => (cell.innerText || '').trim());
      for (let i=0; i<rows.length; i++) {
        const headings = cells(rows[i]).map(value => value.replace(/\s+/g,''));
        const find = pattern => headings.findIndex(label => pattern.test(label));
        const name = find(/^(考试)?课程(名称|名)$/);
        if (name < 0) continue;
        const date = find(/^考试(日[期程]|时间日期)$/);
        const time = find(/^考试(时间|时间段|起止时间)$/);
        const start = find(/^(考试)?开始时间$/);
        const end = find(/^(考试)?结束时间$/);
        if (date < 0 && time < 0 && (start < 0 || end < 0)) continue;
        const code = find(/^课程(代码|编号|号)$/);
        const location = find(/^考试(地点|教室|考场)$|^考场(名称)?$/);
        const campus = find(/^(考试)?校区$/);
        const seat = find(/^(考试)?座位(号|编号)?$/);
        for (const row of rows.slice(i+1)) {
          if (!visible(row)) continue;
          const values = cells(row);
          const at = index => (values[index] || '').slice(0, 256);
          if (!at(name) || values.length !== headings.length) continue;
          results.push({name:at(name),code:at(code),date:at(date),
            time:time >= 0 ? at(time) : start >= 0 && end >= 0 ? [at(start),at(end)].join('–') : '',
            location:[at(campus),at(location)].filter(Boolean).join(' '),seat:at(seat)});
          if (results.length >= 300) return;
        }
        break;
      }
    }
    for (const frame of doc.querySelectorAll('iframe')) {
      if (!visible(frame)) continue;
      try { if (frame.contentDocument) read(frame.contentDocument); } catch (_) {}
    }
  };
  read(document);
  return JSON.stringify(results.slice(0,300));
})()
''';
