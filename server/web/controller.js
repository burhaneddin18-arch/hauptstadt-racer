(() => {
  const params = new URLSearchParams(window.location.search);
  const playerId = params.get("player") === "2" ? 2 : 1;

  const startOverlay = document.getElementById("startOverlay");
  const connectBtn = document.getElementById("connectBtn");
  const connectHint = document.getElementById("connectHint");
  const playerLabel = document.getElementById("playerLabel");
  const connBadge = document.getElementById("connBadge");
  const nameBadge = document.getElementById("nameBadge");
  const speedBadge = document.getElementById("speedBadge");
  const lapBadge = document.getElementById("lapBadge");
  const wheelVisual = document.getElementById("wheelVisual");
  const gasZone = document.getElementById("gasZone");
  const gasZoneRight = document.getElementById("gasZoneRight");
  const gasLabel = document.getElementById("gasLabel");
  const sensorReadout = document.getElementById("sensorReadout");
  const mouthMeter = document.getElementById("mouthMeter");
  const calibBtn = document.getElementById("calibBtn");
  const lightBtn = document.getElementById("lightBtn");
  const brakeBtn = document.getElementById("brakeBtn");
  const hornBtn = document.getElementById("hornBtn");
  const micBtn = document.getElementById("micBtn");
  const mathBtn = document.getElementById("mathBtn");
  const mathModal = document.getElementById("mathModal");
  const mathQuestion = document.getElementById("mathQuestion");
  const mathChoices = document.getElementById("mathChoices");
  const mathCloseBtn = document.getElementById("mathCloseBtn");

  playerLabel.textContent = `Spieler ${playerId} · Samsung Note 20 Funk-Lenkrad`;
  nameBadge.textContent = `P${playerId}`;

  let ws = null;
  let steering = 0;
  let cameraPitch = 0;
  let zeroRoll = 0;
  let zeroPitch = 0;
  let rawRoll = 0;
  let rawPitch = 0;
  let brake = 0;
  let horn = false;
  let headlightsAuto = false;
  let mouthLevel = 0;
  let micActive = false;
  let audioCtx = null;
  let micStream = null;
  let activeMathId = "";
  const activeGasTouches = new Set();

  function clamp(v, min, max) {
    return Math.max(min, Math.min(max, v));
  }

  function applyDeadzone(v, dz = 0.08) {
    if (Math.abs(v) < dz) return 0;
    return (v - Math.sign(v) * dz) / (1 - dz);
  }

  function getThrottleFromTouches() {
    const count = activeGasTouches.size;
    if (count >= 2) return 1.0; // Zwei Daumen = Vollgas
    if (count === 1) return 0.5; // Ein Daumen = Halbgas
    return 0.0;                  // Kein Daumen = Ausrollen
  }

  function updateGasUI() {
    const count = activeGasTouches.size;
    [gasZone, gasZoneRight].forEach((el) => {
      el.classList.toggle("level-1", count === 1);
      el.classList.toggle("level-2", count >= 2);
    });
    if (count >= 2) gasLabel.textContent = "VOLLGAS! (2 Daumen)";
    else if (count === 1) gasLabel.textContent = "Langsam / Halbgas (1 Daumen)";
    else gasLabel.textContent = "Daumen auflegen = GAS";
  }

  function bindGasSurface(el) {
    const handleTouch = (e) => {
      e.preventDefault();
      // Alle Finger auf den Gas-Flächen zählen
      activeGasTouches.clear();
      for (const t of e.touches) {
        const target = document.elementFromPoint(t.clientX, t.clientY);
        if (target && (gasZone.contains(target) || gasZoneRight.contains(target))) {
          activeGasTouches.add(t.identifier);
        }
      }
      updateGasUI();
    };
    el.addEventListener("touchstart", handleTouch, { passive: false });
    el.addEventListener("touchmove", handleTouch, { passive: false });
    el.addEventListener("touchend", handleTouch, { passive: false });
    el.addEventListener("touchcancel", handleTouch, { passive: false });

    // Maus-Fallback für Desktop-Tests
    el.addEventListener("mousedown", () => { activeGasTouches.add("mouse"); updateGasUI(); });
    window.addEventListener("mouseup", () => { activeGasTouches.delete("mouse"); updateGasUI(); });
  }

  bindGasSurface(gasZone);
  bindGasSurface(gasZoneRight);

  // Bremse & Hupe
  const bindHold = (btn, onDown, onUp) => {
    const down = (e) => { e.preventDefault(); onDown(); };
    const up = (e) => { e.preventDefault(); onUp(); };
    btn.addEventListener("touchstart", down, { passive: false });
    btn.addEventListener("touchend", up, { passive: false });
    btn.addEventListener("touchcancel", up, { passive: false });
    btn.addEventListener("mousedown", down);
    window.addEventListener("mouseup", up);
  };

  bindHold(brakeBtn, () => { brake = 1.0; }, () => { brake = 0.0; });
  bindHold(hornBtn, () => { horn = true; navigator.vibrate?.(60); }, () => { horn = false; });

  calibBtn.addEventListener("click", () => {
    zeroRoll = rawRoll;
    zeroPitch = rawPitch;
    navigator.vibrate?.(40);
  });

  lightBtn.addEventListener("click", () => {
    headlightsAuto = !headlightsAuto;
    lightBtn.textContent = headlightsAuto ? "💡 Licht AN" : "💡 Licht";
  });

  mathBtn.addEventListener("click", () => {
    if (ws && ws.readyState === WebSocket.OPEN) {
      ws.send(JSON.stringify({ type: "request_math" }));
    }
  });

  mathCloseBtn.addEventListener("click", () => mathModal.classList.remove("open"));

  // Gyroskop / Beschleunigungssensor (Querformat-Lenkrad)
  function startSensors() {
    window.addEventListener("deviceorientation", (ev) => {
      // Im Querformat entspricht beta dem Kippen links/rechts, gamma der Neigung vor/zurück
      const orientation = screen.orientation?.angle || window.orientation || 90;
      if (orientation === 90 || orientation === -90 || orientation === 270) {
        const sign = orientation === 270 || orientation === -90 ? -1 : 1;
        rawRoll = (ev.beta || 0) * sign;
        rawPitch = (ev.gamma || 0) * sign;
      } else {
        rawRoll = ev.gamma || 0;
        rawPitch = ev.beta || 0;
      }

      const normRoll = applyDeadzone(clamp((rawRoll - zeroRoll) / 38, -1, 1), 0.07);
      const normPitch = applyDeadzone(clamp((rawPitch - zeroPitch) / 32, -1, 1), 0.10);

      // Sanfte Glättung gegen Zittern
      steering = steering * 0.65 + normRoll * 0.35;
      cameraPitch = cameraPitch * 0.72 + normPitch * 0.28;

      wheelVisual.style.transform = `rotate(${steering * 65}deg)`;
      sensorReadout.textContent = `Lenk: ${Math.round(steering * 100)}% · Cam: ${Math.round(cameraPitch * 100)}%`;
    });

    // Optionaler Lichtsensor (Note 20 / Chrome Android)
    if ("AmbientLightSensor" in window) {
      try {
        const sensor = new AmbientLightSensor();
        sensor.addEventListener("reading", () => {
          headlightsAuto = sensor.illuminance < 35;
          lightBtn.textContent = headlightsAuto ? "💡 Auto AN" : "💡 Auto AUS";
        });
        sensor.start();
      } catch (_err) {
        // Ignorieren falls vom Browser deaktiviert
      }
    }

    // Display wach halten
    if ("wakeLock" in navigator) {
      navigator.wakeLock.request("screen").catch(() => {});
    }
  }

  // Live-Mikrofon -> WebSocket PCM16 (16 kHz) für Auto-Stimme & Mund-Animation
  async function toggleMic() {
    if (micActive) {
      micActive = false;
      micBtn.classList.remove("active");
      micBtn.innerHTML = "🎤<br/>SPRECHEN";
      if (micStream) micStream.getTracks().forEach((t) => t.stop());
      if (audioCtx) await audioCtx.close().catch(() => {});
      mouthLevel = 0;
      mouthMeter.style.width = "0%";
      return;
    }

    try {
      micStream = await navigator.mediaDevices.getUserMedia({ audio: true });
      audioCtx = new (window.AudioContext || window.webkitAudioContext)({ sampleRate: 16000 });
      const src = audioCtx.createMediaStreamSource(micStream);
      const proc = audioCtx.createScriptProcessor(1024, 1, 1);

      proc.onaudioprocess = (e) => {
        if (!micActive || !ws || ws.readyState !== WebSocket.OPEN) return;
        const input = e.inputBuffer.getChannelData(0);
        const pcm16 = new Int16Array(input.length);
        let sumSq = 0;
        for (let i = 0; i < input.length; i++) {
          const s = clamp(input[i], -1, 1);
          pcm16[i] = s < 0 ? s * 0x8000 : s * 0x7fff;
          sumSq += s * s;
        }
        const rms = Math.sqrt(sumSq / input.length);
        mouthLevel = clamp((rms - 0.015) * 6.5, 0, 1);
        mouthMeter.style.width = `${Math.round(mouthLevel * 100)}%`;
        ws.send(pcm16.buffer);
      };

      src.connect(proc);
      proc.connect(audioCtx.destination);
      micActive = true;
      micBtn.classList.add("active");
      micBtn.innerHTML = "🔴<br/>MIKRO AN";
    } catch (err) {
      alert("Mikrofon konnte nicht gestartet werden (HTTPS & Erlaubnis prüfen): " + err.message);
    }
  }

  micBtn.addEventListener("click", toggleMic);

  function showMathPrompt(prompt) {
    if (!prompt || !prompt.active) {
      mathModal.classList.remove("open");
      activeMathId = "";
      return;
    }
    if (prompt.target_player && prompt.target_player !== 0 && prompt.target_player !== playerId) {
      return;
    }
    if (activeMathId === prompt.question_id) return;
    activeMathId = prompt.question_id;
    mathQuestion.textContent = prompt.question;
    mathChoices.innerHTML = "";
    prompt.choices.forEach((val) => {
      const btn = document.createElement("button");
      btn.className = "math-choice";
      btn.textContent = val;
      btn.addEventListener("click", () => {
        ws?.send(JSON.stringify({
          type: "math_answer",
          question_id: prompt.question_id,
          answer: val,
        }));
      });
      mathChoices.appendChild(btn);
    });
    mathModal.classList.add("open");
  }

  function connectWS() {
    const proto = location.protocol === "https:" ? "wss:" : "ws:";
    ws = new WebSocket(`${proto}//${location.host}/ws/player/${playerId}`);

    ws.onopen = () => {
      connBadge.textContent = "Verbunden";
      connBadge.className = "badge ok";
      startOverlay.classList.add("hidden");
    };

    ws.onmessage = (ev) => {
      try {
        const msg = JSON.parse(ev.data);
        if (msg.type === "status" || msg.type === "welcome") {
          const st = msg.status;
          const p = st.players?.[String(playerId)];
          if (p) {
            nameBadge.textContent = p.name;
            speedBadge.textContent = `${Math.round(p.speed_kmh)} km/h`;
            lapBadge.textContent = `Runde ${p.lap}/${st.laps}`;
          }
          showMathPrompt(st.math_prompt);
        } else if (msg.type === "haptic") {
          if (msg.kind === "boost") navigator.vibrate?.([80, 40, 160]);
          else if (msg.kind === "wrong") navigator.vibrate?.([180, 60, 180]);
          else navigator.vibrate?.(msg.duration_ms || 120);
        } else if (msg.type === "mouth_ack") {
          mouthMeter.style.width = `${Math.round((msg.level || 0) * 100)}%`;
        }
      } catch (_err) {
        // Ignorieren
      }
    };

    ws.onclose = () => {
      connBadge.textContent = "Getrennt";
      connBadge.className = "badge warn";
      setTimeout(connectWS, 1500);
    };
  }

  // Regelmäßig Sensordaten an den PC senden (~30 Hz)
  setInterval(() => {
    if (!ws || ws.readyState !== WebSocket.OPEN) return;
    ws.send(JSON.stringify({
      type: "input",
      steering: Number(steering.toFixed(3)),
      throttle: getThrottleFromTouches(),
      brake,
      camera_pitch: Number(cameraPitch.toFixed(3)),
      horn,
      headlights_auto: headlightsAuto,
      mouth_level: Number(mouthLevel.toFixed(3)),
    }));
  }, 33);

  connectBtn.addEventListener("click", async () => {
    connectHint.textContent = "Starte Sensoren …";
    try {
      if (typeof DeviceOrientationEvent !== "undefined" && typeof DeviceOrientationEvent.requestPermission === "function") {
        await DeviceOrientationEvent.requestPermission();
      }
    } catch (_err) {
      // Android Chrome benötigt keine requestPermission()
    }
    startSensors();
    connectWS();
  });
})();
