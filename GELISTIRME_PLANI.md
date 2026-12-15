# DEADZONE — Geliştirme Planı

## 1. Mevcut durum özeti

### Güçlü yönler
- Godot 4.7.2 / Forward+ üzerinde çalışan büyük açık dünya ve chunk streaming.
- Bodycam sunumu, monokrom menü teması ve kasvetli atmosfer kimliği oluşmuş.
- Hazır FPS/weapon sistemi, AK ve scope'lu keskin nişancı dahil işlevsel silah envanteri.
- SCP-096'nın temel döngüsü çalışıyor: sakin hâl, yüze bakma tetikleyicisi, çığlık/distress, hızlı kovalamaca, temas hasarı ve sakinleşme.
- Mermiler SCP-096'yı öldürmüyor; yavaşlatma ve sınırlı cephane ekonomisi mevcut.
- Dönen minimap, pusula, hayatta kalma değerleri, envanter, loot kasaları ve el bombası bulunuyor.
- LAN üzerinde 2–10 kişilik online modun temel bağlantı, rol atama ve senkron altyapısı test edilmiş durumda.

### Temel zayıflıklar
1. **Oyun döngüsü kısa:** Kaçmak dışında kazanma hedefi, tur yapısı, ilerleme ve farklı roller yeterince tanımlı değil.
2. **Online mod MVP seviyesinde:** Lobi akışı, yeniden bağlanma, izleyici modu, rol dengesi ve internet üzerinden güvenilir bağlantı eksik.
3. **SCP dengesi ve okunabilirliği:** Tetiklenme, kovalamaca hızı, yavaşlatma ve kurtulma koşulları oyuncuya yeterince net/telegraf edilmiyor.
4. **Performans riski:** 100 km² açık dünya, çim, ağaçlar, çarpışma ve ışıklar düşük/orta donanımda darboğaz oluşturabilir.
5. **İçerik yoğunluğu:** Açık dünya büyük olmasına rağmen tesis, iç mekân, görev noktaları ve gizlenecek alan çeşitliliği sınırlı.
6. **Ses tasarımı:** Rüzgâr, hıçkırık ve çığlık var; ayak sesleri, SCP yakınlık ipuçları, silah Foley'leri ve dinamik mikraj eksik.
7. **Test kalıcılığı:** Geçici test sahneleri silindiği için regresyonları tekrar yakalayacak kalıcı QA paketi yok.
8. **Yayın olgunluğu:** Sürümleme, export doğrulaması, çökme kaydı ve oyuncu profili/ilerleme kalıcılığı eksik.

---

## 2. Tasarım hedefleri

### Ana deneyim
Oyuncu, SCP-096'nın bulunduğu bölgede belgeleri/toplanabilirleri tamamlayıp çıkışa ulaşmaya çalışır. SCP-096'yı öldüremizsiniz; cephane yalnızca kaçış için zaman kazandırır.

### Temel ilkeler
- **Korku, hızdan önce okunabilirlikten gelir:** SCP'nin durumu ses ve poz ile anlaşılmalı.
- **Kaçış her zaman mümkün ama kolay olmamalı:** Görüş hattını kırma, kalabalık alanlar, kapılar ve geçici yavaşlatma alternatifleri sunulmalı.
- **Cephane bir silah değil, zaman satın alır:** Özellikle online modda körlemesine ateş etmek cezalandırılmalı.
- **Her tur farklı rota üretmeli:** Rastgele belge/çıkış noktaları, kapanan kapılar ve değişen kısa yollar.
- **Tek oyunculu ve online aynı çekirdek kuralları paylaşmalı:** Farklı kod yolları yerine tek SCP/silah/sağkalım modeli.

---

## 3. Faz planı

## Faz 0 — Temel stabilizasyon ve ölçüm

**Amaç:** Yeni özellik eklemeden önce oyunu ölçülebilir ve tekrar test edilebilir hâle getirmek.

**Durum (2026-12-15):** ✅ Kalıcı QA paketi (`tests/qa_all.gd` + `tools/run_qa.ps1`, 54/54 PASS) · ✅ Multiplayer smoke testi (host+client, SCP ataması) · ✅ Performans snapshot'ı (test ortamında ~130 FPS, ~1900 draw call — bir sonraki perf hedefi bu) · ✅ Sürüm + açılış logu (`user://deadzone.log`, v0.2.0) · ✅ SCP tehlike telegrafı (bakış açısı/mesafe riski HUD uyarısı) tamamlandı. Gece modu tur 1: yaprak MultiMesh gölge casting kapatıldı, draw call ~1920→1350 (-%30), QA 54/54. Gece modu tur 2 (Faz 1 ilk dilim): spawn çevresinde containment tesisi blockout'u tamamlandı (koridor + depo/hücre/jeneratör, 5 otomatik sürgülü kapı, iç loot kasası, tabelalar, QA 56/56). Gece modu tur 3 (asset): Blender bilardo seti tamamlandı (isteka + 16 numaralı top GLB, mevcut bilardo sahnesine entegre, QA 59/59). Belge(3)→jeneratör gücü→çıkış hedef zinciri iskeleti tamam (tesis içi belge noktaları, güç anahtarı, çıkış kapısı/ışığı, HUD hedef göstergesi; QA 65/65). Gece modu tur 5 (Faz 1): stamina (sprint tüketimi, tükenince koşu kilidi, HUD barı) + saklanma (tesis/açık alanda 2 dolap; gizlenince SCP tetik/arama kesiliyor, 6 sn görüş kaybında sakinleşiyor; QA 72/72). Gece modu tur 6 (Faz 1): mermi yavaşlatma dengesi tamam (gövde 0.9 sn ×0.55, kafa 1.6 sn ×0.38; süreler toplanmaz, tavan 1.6 sn, tek slot en güçlü çarpanı korur; MP rölesi de bölge bayrağını taşıyor; QA 76/76). Gece modu tur 7 (Faz 1): SCP yakınlık geri bildirimi tamam (30 m içinde mesafeye bağlı nabız UI 62→145 BPM + hafif ekran titremesi; ses bu dilime alınmadı, yeni asset indirilmedi; QA 80/80). Gece modu tur 8 (doğrulama): multiplayer smoke testi tur 6 RPC değişikliği sonrası tekrar koşuldu (host+client, SCP ataması OK, loglarda hata yok; düzeltme gerekmedi) + QA'ya MP slow rölesi kafa/gövde bayrak kontrolleri eklendi (82/82). Gece modu tur 9 (Faz 1): yaralanma dengesi tamam (≥8 hasarda hafif 0.6/sn, ≥20'de şiddetli 1.4/sn kanama — tek slot, sargı durdurur; 5 sn hasarsızlıkta 1.2/sn doğal iyileşme; sağlık <35'te hız ×0.75; HUD'da [KANAMA!]/[YARALI] göstergesi; QA 89/89). Gece modu tur 10 (Faz 1): yakınlık nabzına dosyasız sentez ses tamam (çalışma anında üretilen 16-bit lub-dub WAV verisi, BPM faz geçişleriyle senkron vuruş, mesafeye bağlı ses/pitch; dosya indirilmedi; QA 92/92 — headless ortamda ses çıkışı kulakla değil vuruş zamanlaması/stream üzerinden doğrulandı). Gece modu tur 11 (performans): draw-call profili çıkarıldı (kalıcı prob: tests/perf_probe.tscn — görünür mesh ~352 yüzey, gerisi MultiMesh+gölge geçişi; en büyük caster kaynağı fern/moss tekil örnekleri). Düşük riskli azaltma: fern/moss/kabuk döküntüsü ve çalı MultiMesh'inde gölge casting kapatıldı (ana geçiş/görünüm aynı) → toplam draw call 1372→1165 probda, QA snapshot'ında 1358→1152 (−%15; QA 92/92). Gece modu tur 12 (performans): çimen tile birleştirme tamam (OpenGrass tile 8→16 m, yarıçap 65→55 m; tile düğümü ~209→~40, toplam bıçak yoğunluğu aynı, kenar shader fade'iyle korunuyor; draw call probda 1165→1075, QA snapshot'ında 1152→1062; QA 93/93). Gece modu tur 13 (inceleme+düzeltme): orman çift çizimi YOK — global _scatter_forest hiç çağrılmayan ölü koddu (kaldırıldı, -78 satır; prob sayıları tek sistemi doğruluyor: 309 ağaç/25 chunk); chunk boşaltma yollarında _tree_spots birikmesi kapatıldı; QA'ya tek-sistem koruma kontrolleri eklendi (95/95, draw call aynı 1062). Gece modu tur 14 (Faz 1 çıkış kapısı): otomatik tur senaryosu tamam — kaçış zinciri (3 belge→güç→çıkış, sıra kilidi + HUD) ve yakalanma (SCP kovalaması→vuruş→respawn→sakinleşme) tek senaryo olarak QA'da koşuluyor (102/102). Senaryoda bulunan 2 gerçek hata düzeltildi: rage girişinde bayat calm-token ve bayat görüş sayacı rage'i anında iptal edebiliyordu (ikisi de _trigger_rage'de senkronlanıyor). Gece modu tur 15 (Faz 1): kaçış rotaları tamam — tesiste tek dış çıkış vardı; doğu/jeneratör, kuzey/hücre ve güney/ofis duvarlarına kapılı çıkışlar eklendi (toplam 4 dış çıkış, 8 kapı), her rota içten açılma + dışarı ulaşma senaryosuyla doğrulandı (QA 114/114). Faz 1 satırları tamamlandı. Gece modu tur 16 (Faz 2 öncesi doğrulama): multiplayer smoke tur 9-15 sonrası tekrar koşuldu (host+client OK, SCP ataması OK, loglarda hata yok; düzeltme gerekmedi; QA 114/114 + MP röle kontrolleri dahil). Gece modu tur 17 (Faz 2): bağlantı hatası/kopma bildirimleri tamam (sunucu açılamama, bağlanamama ve host düşüşünde HUD mesajı + _mp_last_error kaydı; kopmada avatarlar temizleniyor, SCP kontrolündeki oyuncu FPS'e dönüyor; QA 117/117 + smoke PASS). Gece modu tur 18 (Faz 2): MP oyuncu listesi/rol göstergesi iskeleti tamam (HUD roster: oyuncu sayısı + slot listesi, (SEN) ve SCP-096/HAYATTA KALAN rolleri; bağlanma/kopma/SCP atama-yeniden atama olaylarıyla güncelleniyor, tek oyunculuda gizli; QA 121/121 + smoke PASS). Gece modu tur 19 (Faz 2): uzak avatar rol etiketleri tamam (survivor kapsülünde beyaz "HAYATTA KALAN", SCP modelinde kırmızı "SCP-096" Label3D billboard etiketi; yerel SCP'de gizleniyor, kopmada temizleniyor; QA 124/124 + smoke PASS — smoke, _mp_spawn_avatar @rpc anotasyonunun kaymasını yakaladı, düzeltildi). Gece modu tur 20 (Faz 2): SCP oyuncusu kamera/kontrol ilk dilimi tamam (üst-seviye yumuşatılmış yörünge kamera 5 m, yaw her kare senkron, ayarlar mouse_sens SCP'de de geçerli, sprintte 75→82 FOV; QA 131/131 + smoke PASS). Gece modu tur 21 (Faz 2): SCP kamera çarpışma içeri çekmesi tamam (kafa→hedef ışını duvarı keserse mesafe −0.35 m marjla kısalıyor, içeri çekme anında/açılma yumuşak; QA 133/133 + smoke PASS). Gece modu tur 22 (Faz 2): MP ölüm sonrası izleyici tamam (ölümde 5 sn girdi-kilitli izleyici, süre dolunca otomatik respawn; kopmada anında respawn; SP anında respawn yolu korundu; QA 137/137 + smoke PASS). Gece modu tur 23 (Faz 2): host otoritesi konum clamp'i tamam (rol bazlı azami hız ×1.35 + 2 m pay ile adım sınırı; kelepçelenen konum yayılıyor, ihlal sayacı tutuluyor; QA 140/140 + smoke PASS). Gece modu tur 24 (Faz 2): hasar otoritesi tamam (host yalnızca güncel SCP peer'inden gelen hasarı kabul ediyor, tutar 34 ile sınırlı, survivor/kendine hasar ret + sayaç; QA 145/145 + smoke PASS). Gece modu tur 25 (Faz 2): hasar mesafe doğrulaması tamam (host, SCP→kurban son konum mesafesi 4 m üstündeyse hasarı reddediyor; konum host'un kelepçeli kayıtlarından alınıyor, bilinmeyen konumda fail-closed; QA 147/147 + smoke PASS). Gece modu tur 26 (Faz 2): hasar hız sınırı tamam (host, SCP vuruşları arasında en az 0.5 sn zorluyor; reddedilenler sayaçla izleniyor; QA 149/149 + smoke PASS). Gece modu tur 27 (Faz 2): lobi hazır durumu tamam (R ile hazır işaretleme — çanta açıkken/SCP iken reload çakışmadan; röle hostta gönderen kimliğini zorluyor; rosterda [HAZIR] işareti; kopmada temizleniyor; QA 153/153 + smoke PASS). Gece modu tur 28 (Faz 2): hızlı işaretleşme tamam (F1-F5 beş ön tanımlı ping, röle hostta gönderen kimliğini zorluyor, rol önekli HUD mesajı, geçersiz indeks yok sayılıyor; QA 158/158 + smoke PASS). Gece modu tur 29 (Faz 2): lobi geri sayımı tamam (herkes hazır + en az 2 oyuncu olunca host 3 sn sayıyor, roster başlığında GERI SAYIM, bitince TUR BASLADI yayını; biri hazırdan çekilince sayım iptal; QA 164/164 + smoke PASS). Gece modu tur 30 (Faz 2): yavaşlatma rölesi hız sınırı tamam (hostta gönderen başına 0.25 sn alt sınır + gönderici kimliği zorlaması; tur 8 röle testi limitten izole edildi; QA 167/167 + smoke PASS). Gece modu tur 31 (Faz 2): internet rehberi tamam (INTERNET_REHBERI.md: LAN + UDP 7777 port yönlendirme adımları, CGNAT uyarısı, sorun giderme tablosu, güvenlik notu; README'den bağlantılı; doküman varlığı/içeriği QA'da doğrulanıyor; kod değişikliği yok; QA 168/168 + smoke PASS). Gece modu tur 32 (Faz 2): 5 oyunculu smoke tamam (host + ardışık 4 istemci bağlandı, SCP atamaları ve loglarda hata olmadığı doğrulandı; runner'da -FivePlayer). Senaryoda bulunan spawn yarışı düzeltildi: istemci artık spawn konumu gelmeden konum göndermiyor ve host spawn noktasını clamp tohumu olarak kullanıyor (ilk röle sıçraması/kelepçe gürültüsü kalktı). QA 168/168 + 5p smoke PASS. Gece modu tur 33 (Faz 2): eşzamanlı 2 istemci smoke tamam (runner'da -Concurrent2: iki istemci aynı anda bağlı, SCP rolü tekil + yeniden atama çalışıyor, avatar spawn görülüyor, hata yok). Senaryoda bulunan tekrarlı spawn yayını hatası düzeltildi (aynı rolün spawn'ı artık idempotent; her B katılımı A'yı yeniden SCP yapıp ekstra kamera ekliyordu) ve yeniden atamada clamp tohumu eksikliği giderildi (clamp gürültüsü 0). QA 168/168 + eşzamanlı smoke PASS. Gece modu tur 34 (Faz 2): 10 oyunculu smoke tamam (runner'da -TenPlayer: host + 9 ardışık istemci, 9 peer bağlantısı, 9 SCP ataması, clamp satırı 0, hata yok; Faz 2 çıkış kapısı senaryoları 2/5/10 karşılandı). Gece modu tur 35 (Faz 3): yol işaretleri ilk dilimi tamam (patika boyunca 5 ahşap yön tabelası spawn yönüne dönük: ATEŞ/TESİS/BARİYER/KULE/KULÜBE, küçük çarpışmalı; QA 169/169). Gece modu tur 36 (Faz 3): dinamik ışık/hava ilk dilimi tamam (8 dk döngü: güneş yawı ±35°/eğim ±8°/enerji ±%12 salınımı + standart & volumetrik sis yoğunluğu salınımı, sınırlar içinde; QA 173/173). Gece modu tur 37 (Faz 3): Blender hurda araç propu tamam (wreckcar.glb: pas dokulu gövde, inik lastik, aralık kapı; patikada z=260 doğu ve z=430 batı olmak üzere 2 yerleştirme, çarpışmalı; QA 174/174). Gece modu tur 38 (Faz 3): fırtına anları tamam (240 sn döngüde 36 sn yumuşak zarflı fırtına: sis ×2.1'e kadar yoğunlaşıyor, güneş %35 sönüyor, rüzgar sesi +7 dB; QA 179/179). Gece modu tur 39 (Faz 3): tesis iç donanımı tamam (mevcut Blender generator.glb jeneratör odasına, document_safe.glb depo köşesine çarpışmalı yerleştirildi; QA 180/180). Gece modu tur 41 (Faz 3): kuyu POI'si tamam (z=700 patika doğusunda 2 katmanlı taş halka + vinç direkleri/makara/ip/kova, çarpışmalı; QA 181/181). Gece modu tur 42 (Faz 3): arşiv raf/dosya donanımı tamam (batı holü kuzey duvarına 3 raf ünitesi, 4 katmanlı, renkli dosya kutuları, çarpışmalı; QA 182/182). Gece modu tur 43 (Faz 3): kontrol odası donanımı tamam (batı holü güneyine konsol masası + 3 emissive izleme ekranı (yeşil/mavi/kırmızı alarm) + klavyeler + sandalye + LED'li server rafı, güney kapısını kapatmadan; QA 183/183). Gece modu tur 44 (Faz 3): hücre yalıtım detayı tamam (koridor yüzünde çerçeveli/parmaklıklı/kilitli gözlem penceresi + "HÜCRE-01 KİLİTLİ" tabelası; hücre kırmızı ışığı SCP durumuna bağlı: sakin %12, kapı yakını %45, distress %60, rage'de stroblu tam güç; QA 185/185). Gece modu tur 45 (Faz 3): performans LOD ilk dilimi tamam (uzak chunk halkasında (dist=2) ağaçlar yalnızca gövde MultiMesh'iyle çiziliyor, dist≤1'e yaklaşınca tam rebuild+foliage; probda 1075→950, QA snapshot'ında 1132→1015 draw; QA 187/187). Gece modu tur 46 (Faz 3): PBR/materyal bütünlüğü temel denetimi tamam (`tests/qa_all.gd` `_test_material_integrity`: silah/prop/SCP materyal varlığı, kaynak dokularda 1024px+ kontrolü, metallic/roughness aralıkları, dokulu yüzeylerde UV zorunluluğu, bağlı dokuda düşük çözünürlük yasağı; QA 194/194, draw 1015). Envanter bulgusu: runtime'daki yakın çekim hedeflerine (AK/sniper/SCP/prop) doku bağlı değil (`tex_ws=0`, düz `StandardMaterial3D` renkleri) — 2048px rig ve 1024px PolyHaven doku setleri diskte hazır. Gece modu tur 47 (Faz 3): doku bağlama ilk dilimi tamam (AK düz materyallerine triplanar noise dokusu + ortak noise 256→1024px; sniper/hurda araçta dokusuz varsayılan-beyaz yüzeyler dokulu fallback ile cilalandı — hurda gövde boyası glTF'de beyaz export edilmişti (12 mesh); denetim yardımcıları material_override'ı da okuyacak şekilde düzeltildi, UV denetimi triplanar'ı geçerli sayıyor; QA 197/197). Sıradaki iş: Faz 3 — yakın çekim screenshot denetimi (AK/hurda yakın plan görüntüsüyle doku tutarlılığının görsel doğrulaması).

| İş | Öncelik | Efor | Kabul kriteri |
|---|---:|---:|---|
| Kalıcı otomatik QA sahnesi/paketi oluştur (boot, menü, silah, SCP durumları, envanter, minimap, multiplayer) | P0 | M | Tek komutla tüm kritik sistemler PASS/FAIL raporu verir |
| İki istemcili otomatik multiplayer smoke testi | P0 | M | Host/client bağlantısı, SCP ataması ve senkron 3 ardışık çalışmada hatasız |
| Performans profili: CPU/GPU frame time, draw call, bellek, chunk yükleme süresi | P0 | S | 1080p hedef donanımda en az 60 FPS veya darboğaz raporu |
| Çökme/uyarı kaydı ve sürüm bilgisi | P1 | S | Her açılışta log; çökmede son sistem durumu görünür |
| Bilinen sınırlamaların envanteri: çim alanı, uzak ağaç çarpışması, LAN bağlantısı | P1 | S | README/plan güncel ve yanıltıcı iddia yok |

**Çıkış kapısı:** QA paketi yeşil, performans ölçümü var, sürüm etiketi tanımlı.

---

## Faz 1 — SCP-096 tek oyunculu çekirdek döngü

**Amaç:** Serbest dolaşmaktan, net bir kaçış görevine dönüş.

| İş | Öncelik | Efor | Kabul kriteri |
|---|---:|---:|---|
| Spawn çevresinde tanımlı containment/tesis POI'si: kapılar, koridorlar, gizlenme alanları | P0 | L | Oyuncu en az 3 farklı kaçış rotası kullanabiliyor |
| Tur hedefi: 3 belgeyi topla, gücü aç, çıkışa ulaş | P0 | M | Tek oyuncu turu başlangıç–hedef–çıkış şeklinde tamamlanabiliyor |
| SCP tetikleme adilliği: bakış konisi, görüş çizgisi ve mesafe HUD/telegraf ile gösterilir | P0 | M | Oyuncu neden tetiklendiğini anlayabiliyor; yanlış pozitif yok |
| Saklanma ve görüş kırma: dolaplar/kutular/kısa süreli gizlenme | P0 | M | SCP görüşü kaybettiğinde arama/sakinleşme davranışı tutarlı |
| Stamina + yaralanma sekmesi: koşma, yavaşlama, kanama/iyileşme dengesi | P1 | M | Sınırsız sprint yok; kaçış hâlâ mümkün |
| Mermi yavaşlatma dengesi: isabet başına süre, üst üste binmeme, kafa/gövde farkı | P0 | S | Mermi spam'i kalıcı yavaşlatma yaratmıyor |
| SCP yakınlık geri bildirimi: ses yüksekliği, hafif ekran titremesi, nabız benzeri UI işareti | P1 | S | Oyuncu SCP'nin yakınlığını göremese bile hissedebiliyor |

**Çıkış kapısı:** 10 dakikalık tek oyunculu turda en az bir başarılı kaçış ve bir yakalanma dengeli yaşanabiliyor.

---

## Faz 2 — Online modun gerçek ürüne çevrilmesi

**Amaç:** LAN demosundan güvenilir 2–10 kişilik oyuna geçiş.

| İş | Öncelik | Efor | Kabul kriteri |
|---|---:|---:|---|
| Lobi: hazır durumu, rol göstergesi, harita/tur ayarları, başlatma geri sayımı | P0 | M | Host ve istemciler senkron lobi durumunda başlıyor |
| Host/istemci otorite kurallarını netleştirme: SCP hareketi, hasar ve yavaşlatma doğrulaması | P0 | L | İstemci hilesi hız/hasar değerlerini değiştiremiyor |
| Yeniden bağlanma ve host düşüşü davranışı | P0 | M | Kısa kopmada oyuncu geri dönebiliyor veya net hata mesajı alıyor |
| Ölüm sonrası izleyici modu ve yeniden doğma kuralları | P0 | M | Ölen oyuncu turu izleyip yeni turda geri dönebiliyor |
| SCP oyuncusu kamera/kontrol iyileştirmesi: üçüncü şahıs, hareket hissi, bakış hassasiyeti | P0 | M | SCP oyuncusu yön/hız kontrolünü kaybetmiyor, mide bulantısı yaratmıyor |
| Avatar fidelity: silah/poz senkronu, isim etiketi, takım/rol işareti | P1 | M | Uzak oyuncular yönü ve eylemi anlaşılır şekilde yansıtıyor |
| Metin sohbeti veya hızlı işaretleşme | P1 | M | SCP yakınlığı ve çıkış yönü takımca paylaşılabiliyor |
| İnternet oynanabilirliği: port yönlendirme rehberi veya relay/dedicated seçenekleri | P1 | L | Aynı LAN dışında sorunsuz bağlantı için çözüm dokümante/çalışır |

**Çıkış kapısı:** 2, 5 ve 10 kişilik senaryolar; gecikme, kopma ve rol değişimi testlerinden geçiyor.

---

## Faz 3 — Dünya, sanat ve atmosfer

**Amaç:** Açık dünya büyüklüğünü oynanabilir ve atmosferik yoğunluğa çevirmek.

| İş | Öncelik | Efor | Kabul kriteri |
|---|---:|---:|---|
| Tesis iç mekânları ve ikincil POI'lar: kontrol odası, arşiv, jeneratör, kuyular | P0 | L | Her POI'nin kaçış ve saklanma değeri var |
| Dış dünya iyileştirmesi: yol işaretleri, yıkık araçlar, bariyerler, görünür rota dili | P1 | M | Oyuncu pusula/minimap olmadan ana rotayı kabaca bulabiliyor |
| Dinamik ışık ve hava: zaman, sis yoğunluğu, fırtına anları | P1 | M | SCP kovalamacaları farklı ışık koşullarında tekrar oynanabilir |
| PBR/materyal bütünlüğü: silah, prop ve SCP modellerinde tutarlı çözünürlüklü dokular | P1 | L | Yakın çekimde düşük çözünürlüklü/yamalı yüzey görünmüyor |
| Performans LOD/occlusion: uzak ağaç/prop detaylarının azaltılması | P0 | M | Frame time hedefi korunarak görsel yoğunluk artırılabiliyor |

**Çıkış kapısı:** Ana alanlar görsel olarak ayırt edilebilir; performans bütçesi aşılmıyor.

---

## Faz 4 — Ses, erişilebilirlik ve kullanıcı deneyimi

| İş | Öncelik | Efor | Kabul kriteri |
|---|---:|---:|---|
| Mekânsal ses katmanları: ayak sesleri, silah Foley, kapı/metal, belge etkileşimi | P0 | M | Sesler mesafe ve yüzey bilgisini iletiyor |
| SCP ses dili: sakin nefes/hıçkırık, distress, rage ve yakınlık katmanları | P0 | M | Oyuncu bakmadan SCP durumunu duyabiliyor |
| Dinamik mikraj: müzik/ortam/ses efektleri birbirini bastırmıyor | P1 | S | Bağırış ve silah sesi anlarında kritik ipuçları duyulabiliyor |
| Tuş atama, altyazı/işitsel uyarı seçenekleri, titreme/flaş azaltma | P1 | M | Temel erişilebilirlik ayarları çalışıyor |
| Türkçe UI metinlerinin ve terimlerin tutarlılığı | P1 | S | Menü, HUD ve görev metinleri aynı dili/kavramları kullanıyor |

**Çıkış kapısı:** Ses kapatılsa bile yön/durum ipuçları görsel olarak iletilebiliyor; ses açıkken kritik anlar ayırt ediliyor.

---

## Faz 5 — İlerleme, tekrar oynanabilirlik ve içerik

| İş | Öncelik | Efor | Kabul kriteri |
|---|---:|---:|---|
| Oyuncu profili: istatistikler, tamamlanan turlar, SCP'den kaçış sayısı | P1 | M | Profil kalıcı ve sürüm uyumlu kaydediliyor |
| Günlük/haftalık görevler ve kozmetik kilitler | P2 | M | Oynanışı bozmayan ilerleme hissi |
| Zorluk varyantları: SCP hızı, belge sayısı, görüş mesafesi | P1 | M | Oyuncu zorluğu kendi deneyimine göre seçebiliyor |
| Rastgele olaylar: elektrik kesintisi, yanlış alarm, kapı arızası | P2 | M | Her tur aynı sırayla çözülmüyor |
| Yeni araçlar: flaş, tuzak, ses çıkarıcı, geçici barikat | P1 | L | Her araç SCP'ye karşı farklı risk/ödül yaratıyor |

**Çıkış kapısı:** Oyuncu tek turdan sonra "bir tur daha" motivasyonuna sahip; ilerleme silinmiyor.

---

## Faz 6 — Yayın hazırlığı

| İş | Öncelik | Efor | Kabul kriteri |
|---|---:|---:|---|
| Windows export preset ve temiz kurulum testi | P0 | S | Temiz klasörde oyun açılıyor, eksik dosya yok |
| Sürüm etiketi, ikon ve açılış ekranı finali | P1 | S | Yapı numarası her sahnede tutarlı görünüyor |
| Çökme raporu ve yedek kayıt kurtarma | P1 | M | Bozuk ayar/kayıt oyunu açılamaz hâle getirmiyor |
| Mağaza/demo paketi: ekran görüntüleri, sistem gereksinimleri | P2 | M | Gerçek oyun görüntülerine dayalı tanıtım |
| Özel sunucu veya relay opsiyonu araştırması | P2 | L | İnternet oyuncuları için kalıcı çözüm kararı |

**Çıkış kapısı:** Temiz Windows kurulumunda ana menü, tek oyunculu tur ve online host akışı çalışıyor.

---

## 4. Öncelik sırası: ilk 10 iş

1. **Kalıcı QA paketi + multiplayer smoke testi** — regresyonları bitirir.
2. **Performans profili ve bütçe kararı** — içerik eklemeden önce darboğazları kapatır.
3. **Tesis POI prototipi** — kaçış oyununa mekânsal derinlik verir.
4. **Tur hedefi (belgeler + güç + çıkış)** — serbest dolaşmayı oyuna çevirir.
5. **SCP tetiklenme/algılama adilliği ve telegraflar** — korkuyu haksızlıktan ayırır.
6. **Mermi yavaşlatma/cephane ekonomisi ayarı** — core loop'un kalbidir.
7. **Stamina ve saklanma** — kaçışa alternatifler sunar.
8. **Online lobi + izleyici/yeniden doğma** — 2–10 kişi deneyimini kapatır.
9. **Ses katmanları ve SCP ses dili** — korkunun en ucuz ve etkili artırıcı çözümüdür.
10. **Windows export smoke testi** — her faz sonunda yayınlanabilirlik kontrolü.

---

## 5. Ölçülebilir hedefler

| Alan | Hedef |
|---|---|
| Performans | 1080p'de 60 FPS hedefi; kare süresi ve bellek sürüm notlarına işlenir |
| Yükleme | Ana menüden oynanabilir sahneye geçişte kabul edilebilir süre ve donma hissi yok |
| SCP dengesi | Yeni oyuncu ilk turda tetiklemeyi anlıyor; deneyimli oyuncu kaçış rotası kurabiliyor |
| Cephane ekonomisi | Sürekli ateş kalıcı yavaşlatma yaratmıyor; isabetli atışlar zaman kazandırıyor |
| Multiplayer | 2/5/10 kişide bağlantı, rol atama ve senkron hatasız; gecikmede akıcı avatar hareketi |
| Erişilebilirlik | Kritik ses ipuçlarının görsel karşılığı var; tuşlar yeniden atanabiliyor |
| Stabilite | QA paketi ve export smoke testi her sürümde yeşil |

---

## 6. Alınacak tasarım kararları

1. **Kazanma koşulu:** Belgeler + çıkış mı, süreye dayanma mı, yoksa her ikisi de mi?
2. **SCP rolü:** Hep AI mı, yoksa online'da her tur bir oyuncu mu?
3. **Ceza:** Yakalanma kalıcı ölüm mü, tur sonu mu, puan kaybı mı?
4. **Cephane modeli:** Sadece yavaşlatma mı, kısa süreli görüş kaybı/sersemletme de olacak mı?
5. **Harita bilgisi:** SCP her zaman minimap'te mi işaretli, yoksa yalnızca rage anında mı?
6. **Bakış algısı:** Fotoğraf/kamera eşyaları ayrı mekanik olacak mı, yoksa yalnızca gerçek bakış mı tetikleyecek?

Önerilen varsayılan: Belgeler + güç + çıkış hedefi; online'da SCP rolü tura göre döner; yakalanma turu bitirir; minimap'te SCP yalnızca rage/distress sırasında işaretlenir, sakinken yalnızca yakınlık hissi verilir.

---

## 7. Riskler ve önlemler

| Risk | Etki | Önlem |
|---|---|---|
| Açık dünya performansı | Düşük FPS, takılma | LOD, chunk bütçesi, profil kapısı |
| Online desync/hile | Bozuk tur, haksız avantaj | Host otoritesi, hız/hasar doğrulama, mantıklı sınırlar |
| SCP çok hızlı/zayıf | Oyuncu ya kaçamaz ya korkmaz | Tetik telegrafı, stamina, saklanma ve yavaşlatma ayarı |
| İçerik tekrarı | Oyuncu kısa sürede sıkılır | Rastgele hedefler, POI çeşitliliği, tur olayları |
| Asset lisans/boyut sorunları | Yayın engeli, şişkin paket | Lisans kaydı, doku/LOD optimizasyonu, export boyut denetimi |
| Korku öğesinin görsel harita ile bozulması | Gerilim düşer | SCP işaretini koşullu gösterme ve ses ipuçlarını güçlendirme |

---

## 8. Sonraki sprint önerisi

**Sprint 1 — Temel ve döngü prototipi**
- QA paketi ve performans ölçümü
- Tesis POI prototipi
- Belge/güç/çıkış hedef zinciri
- SCP tetik telegrafı ve yavaşlatma ayarı

**Sprint 2 — Online tamamlama**
- Lobi akışı, izleyici/yeniden doğma, kopma yönetimi
- SCP oyuncu kamera ve avatar senkron iyileştirmesi
- 2/5/10 kişi stres testi

**Sprint 3 — Atmosfer ve ses**
- İç mekân ışık/sis varyasyonları
- SCP ses dili ve mekânsal Foley
- Erişilebilirlik ayarları

Bu sıra, oyunu önce "oynanabilir ve ölçülebilir", sonra "çok oyunculu ve dengeli", en sonunda "atmosferik ve yayınlanabilir" hâle getirir.
