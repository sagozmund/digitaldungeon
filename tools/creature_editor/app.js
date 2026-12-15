(() => {
  "use strict";

  const TYPES = ["Dragons", "Insect", "Beasts", "Fish", "Birds", "Demons", "Plants", "Undead", "Construct"];
  const ELEMENTS = ["Light", "Darkness", "Water", "Fire", "Nature", "Earth"];
  const RARITIES = ["Common", "Uncommon", "Rare", "Epic", "Legendary"];
  const STAT_DEFS = [["hp", "HP"], ["mp", "MP"], ["damage", "Урон"], ["initiative", "Инициатива"]];
  const $ = id => document.getElementById(id);

  let records = [];
  let selectedId = "";
  let fileHandle = null;
  let dirty = false;

  const list = $("species-list");
  const form = $("creature-form");
  const status = $("status");
  const fileInput = $("file-input");

  function fillSelect(select, options) {
    select.replaceChildren(...options.map(value => new Option(value, value)));
  }

  function buildStats() {
    const root = $("stats");
    for (const [key, label] of STAT_DEFS) {
      const row = document.createElement("div");
      row.className = "stat-row";
      const name = document.createElement("span");
      name.className = "stat-name";
      name.textContent = label;
      const base = document.createElement("input");
      base.type = "number"; base.min = "0"; base.max = "9999"; base.step = "1";
      base.id = `base-${key}`; base.setAttribute("aria-label", `${label}, базовое значение`);
      const growth = document.createElement("input");
      growth.type = "number"; growth.min = "0"; growth.max = "999"; growth.step = "0.1";
      growth.id = `growth-${key}`; growth.setAttribute("aria-label", `${label}, рост за уровень`);
      row.append(name, base, growth); root.append(row);
    }
  }

  function setStatus(message, isDirty = false) {
    status.textContent = message;
    status.classList.toggle("dirty", isDirty);
  }

  function markDirty() {
    dirty = true;
    setStatus("Есть несохранённые изменения", true);
  }

  function updateCount() {
    $("record-count").textContent = `${records.length} записей`;
  }

  function renderList() {
    const query = $("search").value.trim().toLocaleLowerCase();
    list.replaceChildren();
    for (const record of records) {
      const label = `${record.name || "Без имени"} ${record.id || ""}`.toLocaleLowerCase();
      if (query && !label.includes(query)) continue;
      const button = document.createElement("button");
      button.type = "button";
      button.className = `species-item${record.id === selectedId ? " active" : ""}`;
      const name = document.createElement("span"); name.textContent = record.name || "Без имени";
      const id = document.createElement("small"); id.textContent = record.id || "без ID";
      button.append(name, id);
      button.addEventListener("click", () => selectRecord(record.id));
      list.append(button);
    }
    updateCount();
  }

  function findRecord(id) { return records.find(record => record.id === id); }

  function splitIds(text) {
    return [...new Set(text.split(",").map(item => item.trim()).filter(Boolean))];
  }

  function selectRecord(id) {
    const record = findRecord(id);
    if (!record) return;
    selectedId = id;
    $("editor-title").textContent = record.name || "Существо";
    $("id").value = record.id || "";
    $("name").value = record.name || "";
    $("type").value = record.type || TYPES[0];
    $("element").value = record.element || ELEMENTS[0];
    $("rarity").value = RARITIES[Number(record.rarity) || 0] || RARITIES[0];
    for (const [key] of STAT_DEFS) {
      $(`base-${key}`).value = record.base_stats?.[key] ?? 0;
      $(`growth-${key}`).value = record.growth?.[key] ?? 0;
    }
    $("starting-spell").value = record.starting_spell || "";
    for (const level of [25, 50, 75]) {
      const pool = record.choice_spells?.[String(level)] ?? record.choice_spells?.[level] ?? [];
      $(`choices-${level}`).value = Array.isArray(pool) ? pool.join(", ") : "";
    }
    $("special-attacks").value = Array.isArray(record.special_attacks) ? record.special_attacks.join(", ") : "";
    $("visual-portrait").value = record.visual_resources?.portrait || "";
    $("visual-scene").value = record.visual_resources?.scene || "";
    $("visual-sprite").value = record.visual_resources?.sprite || "";
    $("delete-record").disabled = false;
    $("duplicate-record").disabled = false;
    setStatus(`Редактируется ${record.id}`);
    renderList();
  }

  function blankRecord() {
    return {
      id: "", name: "Новое существо", type: TYPES[0], element: ELEMENTS[0], rarity: 0,
      base_stats: { hp: 10, mp: 10, damage: 5, initiative: 5 },
      growth: { hp: 1, mp: 1, damage: 0.5, initiative: 0.2 },
      starting_spell: "", choice_spells: { "25": [], "50": [], "75": [] },
      special_attacks: [], visual_resources: { portrait: "", scene: "", sprite: "" }
    };
  }

  function newRecord() {
    selectedId = "";
    const record = blankRecord();
    $("editor-title").textContent = "Новое существо";
    $("id").value = ""; $("name").value = "";
    $("type").value = record.type; $("element").value = record.element; $("rarity").value = RARITIES[0];
    for (const [key] of STAT_DEFS) { $(`base-${key}`).value = record.base_stats[key]; $(`growth-${key}`).value = record.growth[key]; }
    $("starting-spell").value = "";
    for (const level of [25, 50, 75]) $(`choices-${level}`).value = "";
    $("special-attacks").value = "";
    $("visual-portrait").value = ""; $("visual-scene").value = ""; $("visual-sprite").value = "";
    $("delete-record").disabled = true; $("duplicate-record").disabled = true;
    setStatus("Создание нового существа"); renderList();
  }

  function readForm() {
    const id = $("id").value.trim();
    const name = $("name").value.trim();
    if (!id || !/^[A-Za-z0-9_]+$/.test(id)) throw new Error("ID: используйте латинские буквы, цифры и подчёркивание.");
    if (!name) throw new Error("Укажите имя существа.");
    const conflict = records.some(record => record.id === id && record.id !== selectedId);
    if (conflict) throw new Error(`ID «${id}» уже используется.`);
    const baseStats = {}, growth = {};
    for (const [key] of STAT_DEFS) {
      baseStats[key] = Number($(`base-${key}`).value || 0);
      growth[key] = Number($(`growth-${key}`).value || 0);
    }
    return {
      id, name, type: $("type").value, element: $("element").value,
      rarity: RARITIES.indexOf($("rarity").value), base_stats: baseStats, growth,
      starting_spell: $("starting-spell").value.trim(),
      choice_spells: { "25": splitIds($("choices-25").value), "50": splitIds($("choices-50").value), "75": splitIds($("choices-75").value) },
      special_attacks: splitIds($("special-attacks").value),
      visual_resources: { portrait: $("visual-portrait").value.trim(), scene: $("visual-scene").value.trim(), sprite: $("visual-sprite").value.trim() }
    };
  }

  function applyForm(event) {
    event?.preventDefault();
    try {
      const record = readForm();
      const index = records.findIndex(item => item.id === selectedId);
      if (index >= 0) records[index] = record; else records.push(record);
      selectedId = record.id; dirty = true;
      renderList(); selectRecord(record.id);
      setStatus("Изменения применены. Нажмите «Сохранить», чтобы записать JSON.", true);
      return true;
    } catch (error) { setStatus(error.message, true); return false; }
  }

  function makeUniqueId(seed) {
    const stem = seed.toLowerCase().replace(/[^a-z0-9_]+/g, "_").replace(/^\d+/, "").replace(/^_+|_+$/g, "") || "creature";
    let candidate = stem, index = 2;
    while (findRecord(candidate)) candidate = `${stem}_${index++}`;
    return candidate;
  }

  function duplicateRecord() {
    if (!applyForm()) return;
    if (!selectedId) return;
    const source = findRecord(selectedId);
    if (!source) return;
    const copy = structuredClone(source);
    copy.id = makeUniqueId(`${source.id}_variant`);
    copy.name = `${source.name} — вариация`;
    records.push(copy); dirty = true; renderList(); selectRecord(copy.id);
    setStatus("Создана вариация. Нажмите «Сохранить», чтобы записать JSON.", true);
  }

  function deleteRecord() {
    if (!selectedId) return;
    const record = findRecord(selectedId);
    if (!record || !window.confirm(`Удалить «${record.name}» из библиотеки?`)) return;
    records = records.filter(item => item.id !== selectedId);
    selectedId = ""; dirty = true; renderList(); newRecord();
    setStatus("Запись удалена из текущей библиотеки. Нажмите «Сохранить», чтобы подтвердить.", true);
  }

  function acceptLibrary(text, handle = null) {
    let parsed;
    try { parsed = JSON.parse(text); } catch { throw new Error("Файл не является корректным JSON."); }
    if (!parsed || !Array.isArray(parsed.species)) throw new Error("Ожидался JSON-объект с массивом species.");
    const ids = new Set();
    for (const record of parsed.species) {
      if (!record || typeof record !== "object" || !record.id || ids.has(record.id)) throw new Error("В библиотеке найдены записи без ID или повторяющиеся ID.");
      ids.add(record.id);
    }
    records = parsed.species; fileHandle = handle; dirty = false;
    renderList();
    if (records.length) selectRecord(records[0].id); else newRecord();
    setStatus(`Загружено записей: ${records.length}${handle ? ` · ${handle.name}` : ""}`);
  }

  async function openLibrary() {
    if ("showOpenFilePicker" in window) {
      try {
        const [handle] = await window.showOpenFilePicker({
          multiple: false,
          types: [{ description: "JSON-библиотека существ", accept: { "application/json": [".json"] } }]
        });
        const file = await handle.getFile();
        acceptLibrary(await file.text(), handle);
        return;
      } catch (error) { if (error.name === "AbortError") return; }
    }
    fileInput.click();
  }

  async function writeHandle(handle) {
    const writable = await handle.createWritable();
    await writable.write(`${JSON.stringify({ species: records }, null, 2)}\n`);
    await writable.close();
  }

  function downloadLibrary() {
    const blob = new Blob([`${JSON.stringify({ species: records }, null, 2)}\n`], { type: "application/json" });
    const url = URL.createObjectURL(blob);
    const link = document.createElement("a");
    link.href = url; link.download = "creatures.json"; link.click();
    setTimeout(() => URL.revokeObjectURL(url), 1000);
  }

  async function saveLibrary() {
    if (!applyForm()) return;
    if (!records.length) { setStatus("Библиотека пуста. Сохранение отменено."); return; }
    try {
      if (fileHandle) {
        let permission = await fileHandle.queryPermission({ mode: "readwrite" });
        if (permission !== "granted") permission = await fileHandle.requestPermission({ mode: "readwrite" });
        if (permission === "granted") {
          await writeHandle(fileHandle); dirty = false;
          setStatus(`Библиотека сохранена в ${fileHandle.name}.`); return;
        }
      }
      if ("showSaveFilePicker" in window) {
        try {
          fileHandle = await window.showSaveFilePicker({
            suggestedName: "creatures.json",
            types: [{ description: "JSON-библиотека существ", accept: { "application/json": [".json"] } }]
          });
          await writeHandle(fileHandle); dirty = false;
          setStatus(`Библиотека сохранена в ${fileHandle.name}.`); return;
        } catch (error) { if (error.name === "AbortError") return; }
      }
      downloadLibrary(); dirty = false;
      setStatus("JSON скачан как creatures.json. Поместите его в digitaldungeon/data.");
    } catch (error) { setStatus(`Не удалось сохранить: ${error.message}`); }
  }

  async function loadProjectLibrary() {
    try {
      const response = await fetch("../../data/creatures.json", { cache: "no-store" });
      if (!response.ok) throw new Error("Файл не найден рядом с редактором.");
      acceptLibrary(await response.text());
      setStatus("Загружена библиотека проекта. Чтобы сохранить изменения, откройте исходный JSON кнопкой «Открыть JSON».");
    } catch { setStatus("Откройте data/creatures.json через кнопку «Открыть JSON»."); }
  }

  fillSelect($("type"), TYPES); fillSelect($("element"), ELEMENTS); fillSelect($("rarity"), RARITIES);
  buildStats();
  $("new-record").addEventListener("click", newRecord);
  $("search").addEventListener("input", renderList);
  $("open-library").addEventListener("click", openLibrary);
  $("save-library").addEventListener("click", saveLibrary);
  $("load-default").addEventListener("click", loadProjectLibrary);
  $("duplicate-record").addEventListener("click", duplicateRecord);
  $("delete-record").addEventListener("click", deleteRecord);
  form.addEventListener("submit", applyForm);
  form.addEventListener("input", markDirty);
  fileInput.addEventListener("change", async () => {
    const file = fileInput.files?.[0];
    if (!file) return;
    try { acceptLibrary(await file.text()); } catch (error) { setStatus(error.message); }
    fileInput.value = "";
  });
  window.addEventListener("beforeunload", event => { if (dirty) { event.preventDefault(); event.returnValue = ""; } });
  renderList(); newRecord();
})();
