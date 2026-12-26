import { startPopup } from "./popup";

const stop = startPopup(document.getElementById("popup")!);
window.addEventListener("pagehide", stop);
