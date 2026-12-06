// Use the browser's multiline editor so pasting from Google Sheets preserves tabs and rows.
window.openSylvarenWeaponSheet = (onApply) => {
  const dialog = document.createElement("dialog");
  dialog.style.cssText = "background:#192820;color:#f6ebce;border:1px solid #a88d58;border-radius:8px;padding:22px;width:min(30rem,85vw);font:16px sans-serif";
  const label = document.createElement("label");
  label.textContent = "무기 탭에서 ID 제목 행과 무기 행을 함께 복사해 붙여넣으세요.";
  const input = document.createElement("textarea");
  input.rows = 8;
  input.style.cssText = "display:block;box-sizing:border-box;width:100%;margin:14px 0;background:#101d18;color:white;padding:10px";
  label.append(input);
  const controls = document.createElement("div");
  controls.style.cssText = "display:flex;justify-content:flex-end;gap:8px";
  for (const title of ["취소", "적용"]) {
    const button = document.createElement("button");
    button.type = "button";
    button.textContent = title;
    button.style.cssText = "font:inherit;padding:6px 14px;cursor:pointer";
    button.onclick = () => {
      if (title === "적용") onApply(input.value);
      dialog.close();
    };
    controls.append(button);
  }
  dialog.append(label, controls);
  dialog.addEventListener("close", () => dialog.remove(), { once: true });
  document.body.append(dialog);
  dialog.showModal();
  input.focus();
};
