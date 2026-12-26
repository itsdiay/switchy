const status = document.getElementById("status");

fetch("http://127.0.0.1:17890/health")
  .then((response) => {
    if (!response.ok) throw new Error("offline");
    if (status) {
      status.textContent = "Connected to local CallDeck daemon.";
      status.className = "ok";
    }
  })
  .catch(() => {
    if (status) {
      status.textContent = "Daemon offline. Start CallDeck, then reload this popup.";
      status.className = "bad";
    }
  });
