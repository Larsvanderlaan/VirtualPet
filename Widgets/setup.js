const copyButton = document.querySelector("#copy-script");
const status = document.querySelector("#copy-status");

async function enableCopy() {
  if (!navigator.clipboard?.writeText) return;
  try {
    const response = await fetch("/virtualpet-widget.js");
    if (!response.ok) return;
    const source = await response.text();
    copyButton.hidden = false;
    copyButton.addEventListener("click", async () => {
      try {
        await navigator.clipboard.writeText(source);
        status.textContent = "Copied. Paste it into a new Scriptable script.";
      } catch {
        status.textContent = "Open View script and copy the text from there.";
      }
    });
  } catch {
    // The script link remains available if Clipboard setup isn’t supported.
  }
}

enableCopy();
