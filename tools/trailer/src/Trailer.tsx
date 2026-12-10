import React from "react";
import {
  AbsoluteFill,
  Audio,
  Loop,
  OffthreadVideo,
  Sequence,
  interpolate,
  spring,
  staticFile,
  useCurrentFrame,
  useVideoConfig,
} from "remotion";

const GDG_COLORS = ["#4285F4", "#EA4335", "#FBBC04", "#34A853"];

const GdgBar: React.FC<{ width?: number; height?: number }> = ({
  width = 240,
  height = 6,
}) => (
  <div style={{ display: "flex", gap: 6, width }}>
    {GDG_COLORS.map((c) => (
      <div
        key={c}
        style={{
          flex: 1,
          height,
          borderRadius: 4,
          backgroundColor: c,
          boxShadow: `0 0 14px ${c}88`,
        }}
      />
    ))}
  </div>
);

const Pill: React.FC<{ text: string; color?: string }> = ({
  text,
  color = "#4285F4",
}) => (
  <div
    style={{
      display: "inline-flex",
      alignItems: "center",
      padding: "8px 18px",
      borderRadius: 999,
      backgroundColor: "rgba(10, 14, 24, 0.84)",
      border: `2px solid ${color}`,
      color: "#F8FAFC",
      fontSize: 20,
      fontWeight: 700,
      letterSpacing: 0.4,
      boxShadow: `0 4px 18px ${color}44`,
    }}
  >
    {text}
  </div>
);

const FullClip: React.FC<{
  src: string;
  zoomFrom?: number;
  zoomTo?: number;
  durationInFrames: number;
  clipDuration?: number;
  dim?: number;
}> = ({ src, zoomFrom = 1.0, zoomTo = 1.07, durationInFrames, clipDuration = 72, dim = 0.28 }) => {
  const frame = useCurrentFrame();
  const scale = interpolate(frame, [0, durationInFrames], [zoomFrom, zoomTo], {
    extrapolateRight: "clamp",
  });
  const fade = interpolate(
    frame,
    [0, 10, durationInFrames - 10, durationInFrames],
    [0, 1, 1, 0],
    { extrapolateLeft: "clamp", extrapolateRight: "clamp" }
  );
  return (
    <AbsoluteFill style={{ opacity: fade, backgroundColor: "#060912" }}>
      <Loop durationInFrames={clipDuration}>
        <OffthreadVideo
          src={staticFile(src)}
          muted
          style={{
            width: "100%",
            height: "100%",
            objectFit: "cover",
            transform: `scale(${scale})`,
          }}
        />
      </Loop>
      <AbsoluteFill
        style={{
          background: `linear-gradient(180deg, rgba(6,9,18,${dim + 0.15}) 0%, rgba(6,9,18,${dim * 0.6}) 48%, rgba(6,9,18,${dim + 0.45}) 100%)`,
        }}
      />
    </AbsoluteFill>
  );
};

// Sahne 1: Sinematik 4-Maskot Açılış (0 - 4.5s)
const SceneIntro: React.FC = () => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const pop = spring({ frame, fps, config: { damping: 14, stiffness: 120 } });
  const subOp = interpolate(frame, [20, 40], [0, 1], { extrapolateRight: "clamp" });
  return (
    <AbsoluteFill>
      <FullClip src="clips/hero_orbit.mp4" durationInFrames={135} zoomFrom={1.0} zoomTo={1.1} dim={0.22} />
      <AbsoluteFill
        style={{
          justifyContent: "center",
          alignItems: "center",
          textAlign: "center",
          padding: 48,
        }}
      >
        <div
          style={{
            transform: `scale(${0.82 + 0.18 * pop})`,
            opacity: pop,
            display: "flex",
            flexDirection: "column",
            alignItems: "center",
            gap: 16,
          }}
        >
          <GdgBar width={280} height={7} />
          <div
            style={{
              fontSize: 82,
              fontWeight: 900,
              color: "#FFFFFF",
              letterSpacing: 3,
              textShadow: "0 8px 36px rgba(0,0,0,0.85), 0 0 28px rgba(66,133,244,0.55)",
            }}
          >
            MERGE CONFLICT
          </div>
          <div
            style={{
              opacity: subOp,
              fontSize: 28,
              fontWeight: 700,
              color: "#E2E8F0",
              backgroundColor: "rgba(9,13,24,0.75)",
              padding: "10px 26px",
              borderRadius: 14,
              border: "1px solid rgba(255,255,255,0.18)",
            }}
          >
            GDG on Campus · 3D Tarayıcı Bomba Arenası · v3.0
          </div>
        </div>
      </AbsoluteFill>
    </AbsoluteFill>
  );
};

// Sahne 2: Merge Conflict Nedir? (4.5 - 10s)
const SceneWhatIs: React.FC = () => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const slide = spring({ frame, fps, config: { damping: 16 } });
  return (
    <AbsoluteFill>
      <FullClip src="clips/feature_combat.mp4" durationInFrames={165} zoomFrom={1.04} zoomTo={1.12} dim={0.25} />
      <AbsoluteFill
        style={{
          justifyContent: "space-between",
          padding: "46px 64px",
        }}
      >
        <div style={{ transform: `translateY(${(1 - slide) * -30}px)`, opacity: slide }}>
          <GdgBar width={160} height={5} />
          <div style={{ fontSize: 52, fontWeight: 900, color: "#FFF", marginTop: 12, textShadow: "0 4px 20px #000" }}>
            MERGE CONFLICT NEDİR?
          </div>
          <div style={{ fontSize: 25, color: "#E2E8F0", marginTop: 6, maxWidth: 820, textShadow: "0 2px 12px #000" }}>
            Dash, Android, Firebase Alev ve Meet Kamera maskotlarının aynı arenada kapıştığı, kurulumsuz 3D çok oyunculu bomba oyunu.
          </div>
        </div>
        <div style={{ display: "flex", gap: 14, flexWrap: "wrap" }}>
          <Pill text="Sıfır Kurulum · Tarayıcıda" color="#4285F4" />
          <Pill text="Tek Kişi & Botlar" color="#34A853" />
          <Pill text="Aynı Ekranda 2-4 Oyuncu" color="#FBBC04" />
          <Pill text="LAN · P2P · Çevrimiçi" color="#EA4335" />
        </div>
      </AbsoluteFill>
    </AbsoluteFill>
  );
};

// Sahne 3: Nasıl Oynanır? (10 - 16s)
const SceneHowToPlay: React.FC = () => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const showSecond = frame >= 90;
  const pop = spring({ frame: frame % 90, fps, config: { damping: 15 } });
  return (
    <AbsoluteFill>
      {!showSecond ? (
        <FullClip src="clips/mode_overclock.mp4" durationInFrames={90} zoomFrom={1.0} zoomTo={1.08} dim={0.26} />
      ) : (
        <FullClip src="clips/mode_loot_fiesta.mp4" durationInFrames={90} zoomFrom={1.02} zoomTo={1.1} dim={0.26} />
      )}
      <AbsoluteFill style={{ justifyContent: "space-between", padding: "44px 64px" }}>
        <div>
          <div style={{ fontSize: 20, fontWeight: 800, color: "#34A853", letterSpacing: 2 }}>
            NASIL OYNANIR?
          </div>
          <div style={{ fontSize: 50, fontWeight: 900, color: "#FFF", textShadow: "0 4px 20px #000" }}>
            {!showSecond ? "KUTULARI KIR · ZİNCİRLEME PATLAT" : "GÜÇLENDİRMELERİ TOPLA · SON AYAKTA KAL"}
          </div>
        </div>
        <div
          style={{
            display: "flex",
            gap: 14,
            flexWrap: "wrap",
            transform: `translateY(${(1 - pop) * 24}px)`,
            opacity: pop,
          }}
        >
          {!showSecond ? (
            <>
              <Pill text="WASD / Oklar: Hareket" color="#4285F4" />
              <Pill text="Boşluk / Enter: Bomba Bırak" color="#EA4335" />
              <Pill text="E / Shift: Uzaktan Patlat & Aksiyon" color="#FBBC04" />
              <Pill text="Gamepad & Mobil Dokunmatik" color="#34A853" />
            </>
          ) : (
            <>
              <Pill text="Menzil & Çoklu Bomba" color="#FBBC04" />
              <Pill text="Push: Bombayı Tekmele" color="#4285F4" />
              <Pill text="Firewall: Tek Patlama Kalkanı" color="#34A853" />
              <Pill text="Deploy: Uzaktan Patlatma" color="#EA4335" />
            </>
          )}
        </div>
      </AbsoluteFill>
    </AbsoluteFill>
  );
};

// Sahne 4: 4 Tema · 5 Harita Şekli · Kombinlenebilir Modlar (16 - 23.5s)
const SceneModesMontage: React.FC = () => {
  const frame = useCurrentFrame();
  const seg = frame < 75 ? 0 : frame < 150 ? 1 : 2;
  const items = [
    {
      clip: "clips/mode_ddos_storm.mp4",
      badge: "YILBAŞI DİYARI + DDOS FIRTINASI",
      sub: "Kutular azalınca gökten uyarı halkalarıyla aktif bombalar yağar!",
      color: "#F9AB00",
    },
    {
      clip: "clips/mode_memory_leak.mp4",
      badge: "MAGMA ÇEKİRDEĞİ + BELLEK SIZINTISI",
      sub: "Kırmızı yanıp sönen kareler açılır — kalkanın olsa bile düşersin!",
      color: "#EA4335",
    },
    {
      clip: "clips/mode_blackout.mp4",
      badge: "KAMPÜS LAB + ELEKTRİK KESİNTİSİ",
      sub: "Zifiri karanlıkta yalnızca fenerin ve akustik patlama sesleri!",
      color: "#42A5F5",
    },
  ];
  const cur = items[seg];
  return (
    <AbsoluteFill>
      <FullClip
        key={cur.clip}
        src={cur.clip}
        durationInFrames={75}
        zoomFrom={1.03}
        zoomTo={1.12}
        dim={0.22}
      />
      <AbsoluteFill style={{ justifyContent: "space-between", padding: "44px 64px" }}>
        <div style={{ display: "flex", alignItems: "center", gap: 14 }}>
          <Pill text="4 TEMA · 5 HARİTA ŞEKLİ · KOMBİNLENEBİLİR MODLAR" color="#FFFFFF" />
        </div>
        <div
          style={{
            backgroundColor: "rgba(8, 12, 22, 0.84)",
            borderLeft: `6px solid ${cur.color}`,
            padding: "18px 26px",
            borderRadius: 12,
            maxWidth: 880,
          }}
        >
          <div style={{ fontSize: 38, fontWeight: 900, color: cur.color }}>{cur.badge}</div>
          <div style={{ fontSize: 24, color: "#F1F5F9", marginTop: 4 }}>{cur.sub}</div>
        </div>
      </AbsoluteFill>
    </AbsoluteFill>
  );
};

// Sahne 5: YENİ Macera Modu — Prosedürel Zindan + 4 Olay (23.5 - 31s)
const SceneAdventure: React.FC = () => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const pop = spring({ frame, fps, config: { damping: 14 } });
  return (
    <AbsoluteFill>
      <FullClip src="clips/mode_adventure.mp4" durationInFrames={225} zoomFrom={1.0} zoomTo={1.1} dim={0.20} />
      <AbsoluteFill style={{ justifyContent: "space-between", padding: "44px 64px" }}>
        <div style={{ transform: `scale(${0.92 + 0.08 * pop})`, opacity: pop }}>
          <div style={{ fontSize: 22, fontWeight: 900, color: "#FFD54F", letterSpacing: 2.5 }}>
            v3.0 YENİ OYUN MODU
          </div>
          <div style={{ fontSize: 58, fontWeight: 900, color: "#FFFFFF", textShadow: "0 6px 28px #000" }}>
            MACERA MODU · PROSEDÜREL ZİNDAN
          </div>
          <div style={{ fontSize: 24, color: "#E2E8F0", maxWidth: 860, textShadow: "0 2px 14px #000" }}>
            Her maçta benzersiz 21×17 labirent, yakın takip kamerası ve tek tek açılıp kapatılabilen 4 sürpriz olay!
          </div>
        </div>
        <div style={{ display: "flex", gap: 12, flexWrap: "wrap" }}>
          <Pill text="Gizli Terminaller (E)" color="#00E5FF" />
          <Pill text="Arena Kralı Aracı: Radar + Bomba Fırlat" color="#FFD54F" />
          <Pill text="Gezgin Rogue Bug" color="#E040FB" />
          <Pill text="Kısa Devre Kapısı" color="#42A5F5" />
        </div>
      </AbsoluteFill>
    </AbsoluteFill>
  );
};

// Sahne 6: Final / CTA (31 - 36s)
const SceneOutro: React.FC = () => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const pop = spring({ frame, fps, config: { damping: 14, stiffness: 110 } });
  return (
    <AbsoluteFill>
      <FullClip src="clips/hero_orbit.mp4" durationInFrames={150} zoomFrom={1.08} zoomTo={1.18} dim={0.42} />
      <AbsoluteFill
        style={{
          justifyContent: "center",
          alignItems: "center",
          textAlign: "center",
          gap: 18,
        }}
      >
        <div
          style={{
            transform: `scale(${0.86 + 0.14 * pop})`,
            opacity: pop,
            display: "flex",
            flexDirection: "column",
            alignItems: "center",
            gap: 18,
          }}
        >
          <GdgBar width={320} height={7} />
          <div
            style={{
              fontSize: 74,
              fontWeight: 900,
              color: "#FFFFFF",
              letterSpacing: 3,
              textShadow: "0 6px 32px rgba(0,0,0,0.9)",
            }}
          >
            MERGE CONFLICT
          </div>
          <div style={{ fontSize: 28, fontWeight: 700, color: "#CBD5E1" }}>
            Arkadaşlarını çağır · LAN, P2P veya Çevrimiçi hemen kapış!
          </div>
          <div
            style={{
              marginTop: 8,
              padding: "16px 40px",
              borderRadius: 999,
              backgroundColor: "#4285F4",
              color: "#FFFFFF",
              fontSize: 32,
              fontWeight: 900,
              letterSpacing: 1,
              boxShadow: "0 8px 32px rgba(66,133,244,0.65)",
            }}
          >
            games.selcukdinc.dev
          </div>
        </div>
      </AbsoluteFill>
    </AbsoluteFill>
  );
};

export const MergeConflictTrailer: React.FC = () => {
  return (
    <AbsoluteFill
      style={{
        backgroundColor: "#060912",
        fontFamily: "system-ui, -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif",
      }}
    >
      <Audio src={staticFile("music.mp3")} volume={0.85} />
      <Sequence from={0} durationInFrames={135}>
        <SceneIntro />
      </Sequence>
      <Sequence from={135} durationInFrames={165}>
        <SceneWhatIs />
      </Sequence>
      <Sequence from={300} durationInFrames={180}>
        <SceneHowToPlay />
      </Sequence>
      <Sequence from={480} durationInFrames={225}>
        <SceneModesMontage />
      </Sequence>
      <Sequence from={705} durationInFrames={225}>
        <SceneAdventure />
      </Sequence>
      <Sequence from={930} durationInFrames={150}>
        <SceneOutro />
      </Sequence>
    </AbsoluteFill>
  );
};
