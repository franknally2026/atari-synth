# Atari POKEY Synth — Podręcznik użytkownika

*Język: [English](USER_GUIDE_EN.md) · **Polski***

Witaj! To praktyczny przewodnik po *graniu* na syntezatorze. Przeprowadzi Cię od
pierwszego dźwięku aż po nagranie całej sekwencji z perkusją i zapisanie własnych
brzmień. Nie potrzebujesz znać asemblera ani teorii — po prostu usiądź przy
klawiaturze i wykonuj kolejne kroki.

---

## Spis treści

- [1. Uruchamianie](#1-uruchamianie)
- [2. Co widać na ekranie](#2-co-widać-na-ekranie)
- [3. Granie pierwszych dźwięków](#3-granie-pierwszych-dźwięków)
- [4. Zmiana brzmienia joystickiem](#4-zmiana-brzmienia-joystickiem)
- [5. Samouczki](#5-samouczki)
  - [5.1 Kształtowanie brzmienia (obwiednia)](#51-kształtowanie-brzmienia-obwiednia)
  - [5.2 Dodaj vibrato (LFO)](#52-dodaj-vibrato-lfo)
  - [5.3 Pogrub brzmienie (detune)](#53-pogrub-brzmienie-detune)
  - [5.4 Nastrój instrument (tryb 16-bit)](#54-nastrój-instrument-tryb-16-bit)
  - [5.5 Solo z glissandem (portamento)](#55-solo-z-glissandem-portamento)
  - [5.6 Arpeggia](#56-arpeggia)
  - [5.7 Rozjaśnij brzmienie (filtr górnoprzepustowy)](#57-rozjaśnij-brzmienie-filtr-górnoprzepustowy)
  - [5.8 Dodaj perkusję](#58-dodaj-perkusję)
  - [5.9 Nagraj sekwencję (sekwencer)](#59-nagraj-sekwencję-sekwencer)
  - [5.10 Dodaj ścieżkę perkusji do sekwencji](#510-dodaj-ścieżkę-perkusji-do-sekwencji)
  - [5.11 Zapisz i przywołaj brzmienia (presety)](#511-zapisz-i-przywołaj-brzmienia-presety)
  - [5.12 Zagraj utwór i kręć gałkami](#512-zagraj-utwór-i-kręć-gałkami)
- [6. Ściąga ze sterowaniem](#6-ściąga-ze-sterowaniem)
- [7. Rozwiązywanie problemów / FAQ](#7-rozwiązywanie-problemów--faq)
- [8. Wskazówki](#8-wskazówki)

---

## 1. Uruchamianie

Wczytaj `synth.xex` na Atari 8-bit — program jest robiony pod **PAL**; na NTSC
działa z drobnymi różnicami w stroju — (albo `./build.sh run`, żeby
uruchomić emulator). Panelem sterowania kieruje **joystick w porcie 1** — albo
zamiast niego użyj **klawiszy strzałek** i skrótów literowych, więc wystarczy sama
klawiatura. Jeśli masz **wiosełko (paddle)**, podłącz je do portu 1 — będzie
działać jak prawdziwa gałka (zob. rozdział 4).

Po uruchomieniu zobaczysz panel sterowania u góry ekranu i narysowaną klawiaturę
pianina na dole. To wszystko — możesz grać.

---

## 2. Co widać na ekranie

- **Panel (góra):** rzędy **gałek** i przełączników — to są regulatory brzmienia.
  Jeden regulator naraz jest **podświetlony** (jego etykieta narysowana w negatywie
  na pomarańczowym pasku);
  to właśnie nim steruje joystick (albo klawisze strzałek).
- **Nazwa dźwięku (prawy górny róg):** pokazuje to, co właśnie brzmi — trzymany
  klawisz, np. `C 4` (albo `DRM`, `KIK`, `HAT` dla klawiszy perkusji); gdy nie
  grasz — dźwięk odtwarzany przez sekwencer; w pozostałych przypadkach pole jest
  puste.
- **Rysunek obwiedni (strona 1, między dwiema kolumnami):** mały wykres kształtu
  głośności dźwięku (zob. 5.1).
- **Wskaźniki VU:** paseczki, które zapalają się, pokazując, który z czterech
  głosów gra.
- **Linia podpowiedzi** tuż nad klawiaturą pokazuje przydatne klawisze dla tego, co
  właśnie robisz (np. `TAB=NEXT PAGE   OPTION=HOLD`).
- **Klawiatura pianina (dół):** naciśnięty klawisz się podświetla.

Panel ma **trzy strony**, pogrupowane według tego, co robią. Strony przełączasz
klawiszem **Tab** (**Shift+Tab** cofa o stronę), albo po prostu przewijasz
zaznaczenie w górę/dół poza koniec strony, a ono samo przechodzi na następną.

- **Strona 1 — Voice (głos):** sam instrument — fala, głośność, oktawa, zegar, LFO
  (vibrato), obwiednia (attack/decay/sustain/release) i oba regulatory arpeggiatora.
- **Strona 2 — FX / Patch:** detune, filtr górnoprzepustowy, glissando, presety,
  cel i kształt LFO oraz obwiednia wysokości.
- **Strona 3 — Sequencer:** tempo (w BPM), perkusja, rytm, swing, 16-krokowa
  siatka, na której budujesz bity, oraz odtwarzacz utworów (SONG, BASS — zob. 5.12).

---

## 3. Granie pierwszych dźwięków

Klawiszy liter i cyfr używa się jak klawiatury jednooktawowego pianina:

```
czarne klawisze:   2   3       5   6   7       9   0
białe klawisze:  Q   W   E   R   T   Y   U   I   O   P
gra:             C   D   E   F   G   A   B   C   D   E
```

- **Górny rząd białych** `Q W E R T Y U I O P` gra dźwięki naturalne.
- **Rząd cyfr** `2 3 5 6 7 9 0` gra krzyżyki (czarne klawisze).
- `1`, `4` i `8` to klawisze **perkusji** — werbel, stopa i hi-hat (więcej
  dalej). Tak jak w prawdziwym pianinie, w tych dwóch miejscach nie ma czarnego
  klawisza, więc `4` i `8` są wolne dla perkusji.

Naciśnij kilka klawiszy. Powinieneś usłyszeć dźwięki, zobaczyć podświetlony
klawisz i nazwę dźwięku w prawym górnym rogu.

**Granie akordów:** Atari rozpoznaje tylko jeden klawisz naraz, więc żeby
przytrzymać akord, albo zagraj dźwięki szybko po kolei (przez chwilę wybrzmiewają
razem), albo przytrzymaj klawisz konsoli **OPTION** jako pedał sustain — wtedy
każdy zagrany dźwięk wybrzmiewa, dopóki nie puścisz OPTION.

**Szybka zmiana oktawy:** klawisze `<` i `>` (bez Shift) przesuwają całą
klawiaturę o oktawę w dół lub w górę, niezależnie od tego, który regulator jest
podświetlony.

---

## 4. Zmiana brzmienia joystickiem

Wszystko na panelu zmienia się tak samo:

1. **Wychyl joystick w górę lub w dół**, żeby przesunąć podświetlenie na regulator,
   który chcesz zmienić. (Wychylaj dalej w tę samą stronę, by przewijać przez
   wszystkie regulatory; lista zawija się, a strona przeskakuje automatycznie.)
2. **Wychyl w lewo lub w prawo**, żeby ten regulator zmniejszyć lub zwiększyć.
   Przytrzymaj — działa autopowtarzanie.

To cały interfejs. Graj dźwięk podczas kręcenia gałką, żeby słyszeć zmianę na
żywo. Spróbuj teraz: wybierz **VOLUME** i wychylaj w lewo/prawo — dźwięk
robi się cichszy i głośniejszy.

**Bez joysticka? Użyj klawiatury.** **Klawisze strzałek odwzorowują joystick**
(góra/dół wybierają, lewo/prawo regulują). **Tab** przeskakuje na następną stronę,
a **Shift+Tab** na poprzednią. A każdy regulator ma jednoklawiszowy skrót — jego
**podkreślona litera** od razu na niego przeskakuje (np. `V` → VOLUME, `D` → DECAY,
`G` → GLIDE). Kilka używa **Shift+litera** (ich litera jest podkreślona i
dodatkowo narysowana w negatywie), np. `Shift+W` → WAVEFORM, `Shift+T` → TEMPO.

**Masz wiosełko (paddle)? Użyj go jak gałki.** Wiosełko w porcie joysticka 1
kręci bezpośrednio podświetlonym regulatorem: obracasz, a wartość podąża za
gałką (do oporu w prawo = maksimum). Działa tylko wtedy, gdy nim kręcisz, więc
klawisze i joystick działają równolegle — a bez podłączonego wiosełka nic się
nie zmienia.

> W całym przewodniku „**wybierz X**” oznacza *przesuń podświetlenie na X* (joystick
> w górę/dół, klawisze strzałek albo skrót literowy), a „**zwiększ/zmniejsz X**”
> oznacza *wychyl w prawo/lewo* (albo strzałka w prawo/lewo).

---

## 5. Samouczki

Każdy samouczek jest niezależny. Graj dźwięk (albo przytrzymaj go) podczas
wprowadzania zmian, żeby je słyszeć.

### 5.1 Kształtowanie brzmienia (obwiednia)

**Obwiednia** decyduje, jak dźwięk narasta i wygasa: **ATTACK** (jak szybko się
pojawia), **DECAY** (jak szybko opada do poziomu podtrzymania), **SUSTAIN**
(poziom utrzymywany, dopóki trzymasz klawisz), **RELEASE** (jak szybko wygasa po
puszczeniu klawisza). Mały wykres między dwiema kolumnami na stronie 1 rysuje
ten kształt i odświeża się, gdy zmieniasz którykolwiek z tych czterech
regulatorów (albo VOLUME), więc widzisz, co robisz.

**Zrób organy (od razu brzmi, trzyma się, szybko gaśnie):**
1. Wybierz **ATTACK** i ustaw na **0** (0 = natychmiast: dźwięk startuje od razu
   z pełną głośnością).
2. Wybierz **SUSTAIN** i ustaw **wysoko** (12–15).
3. Wybierz **RELEASE** i ustaw na **2–3**.
4. Przytrzymaj klawisz — od razu jest głośny, trzyma się równo i szybko cichnie
   po puszczeniu.

**Zrób miękki pad (powolne narastanie):**
1. **ATTACK** zwiększ do **6–8** — dźwięki będą się powoli pojawiać.
2. **RELEASE** zwiększ do **8+** — będą też powoli wygasać.
3. Przytrzymaj OPTION i zagraj kilka dźwięków — powolny, narastający akord.

**Zrób szarpnięcie (gaśnie nawet przy trzymanym klawiszu):**
1. **ATTACK 0**, **DECAY 4**, **SUSTAIN 0**.
2. Przytrzymaj klawisz — dźwięk szarpie i sam zanika.

**Dodaj opadanie wysokości (szarpnięcia, „zapy”, tomy):**
1. Wybierz **PITCH ENV** (strona 2 — `Shift+I`) i zwiększ. Każdy nowy dźwięk
   zaczyna się teraz odrobinę za wysoko i szybko opada na właściwą wysokość.
2. Małe wartości (2–4) wyostrzają atak szarpnięcia; **15** to spadek o mniej
   więcej cztery półtony w ciągu jednej trzeciej sekundy — „zap” albo tom.
3. Ustaw z powrotem na **OFF**, by dźwięki były zwykłe. (Działa w każdym trybie
   CLOCK; przy włączonym GLIDE dźwięki, które zsuwają się z poprzedniego, nie
   dostają tego opadania.)

### 5.2 Dodaj vibrato (LFO)

**LFO** kołysze wysokością dźwięku w górę i w dół, dając vibrato.

1. Wybierz **LFO DEPTH** i zwiększ do około **6**. Zagraj dźwięk — usłyszysz
   kołysanie wysokości.
2. Wybierz **LFO RATE** i wyreguluj, jak *szybko* się kołysze.
3. Ustaw **LFO DEPTH** z powrotem na **0**, by wyłączyć vibrato.

Mała głębia + średnie tempo = delikatne migotanie. Duża głębia + wolne tempo =
głębokie, powolne zaginanie wysokości. RATE i DEPTH są od siebie niezależne —
nawet głębokie vibrato może być szybkie (RATE sięga od powolnego ~0,2 Hz do
~10 Hz). Głębia jest dopasowana do wysokości każdego dźwięku, więc vibrato brzmi
podobnie na całej klawiaturze.

**Co jeszcze potrafi LFO** (dwa dodatkowe regulatory na stronie 2):
- **LFO DEST** (`F`) wybiera, czym LFO porusza: **PITCH** (vibrato, ustawienie
  domyślne), **VOLUME** (tremolo — głośność pulsuje, opadając najwyżej o połowę
  LFO DEPTH) albo **FILTER** (przesuwa HP FILTER w górę i w dół wokół jego
  ustawienia — najpierw ustaw HP FILTER powyżej 0; tak jak sam filtr, nie działa
  to w 16-BIT).
- **LFO SHAPE** (`Shift+E`) wybiera, jak się porusza: **TRIANG** (płynnie w górę
  i w dół, ustawienie domyślne), **SQUARE** (skacze między dwiema wartościami),
  **RAMP** (narasta, po czym wraca skokiem) albo **RANDOM** (nowa losowa wartość
  w każdym cyklu).

Wypróbuj LFO DEST = VOLUME z LFO DEPTH około 10, by uzyskać tremolo, albo
LFO SHAPE = RANDOM przy PITCH — wyjdzie bulgoczące, „komputerowe” brzmienie.

### 5.3 Pogrub brzmienie (detune)

**DETUNE** włącza **unisono**: każdy zagrany dźwięk brzmi na *dwóch* głosach,
z których drugi jest lekko obniżony, więc dudnią ze sobą, dając gęste brzmienie z
efektem chorus.

1. Wybierz **DETUNE** (strona 2 — skrót `N`) i zwiększ do **4–10**.
2. Zagraj pojedynczy dźwięk — usłyszysz migotanie/dudnienie. Wyższe DETUNE =
   szybsze dudnienie; niższe dźwięki dają ładny, powolny chorus.
3. Ustaw DETUNE na **0**, by każdy dźwięk grał jeden, czysto nastrojony głos.

(Kompromis: skoro każdy dźwięk zajmuje dwa głosy, naraz może wybrzmiewać
**o połowę mniej dźwięków** — 2 zamiast 4, albo 1 przy włączonej perkusji.
Działa też z GLIDE, arpeggiatorem, sekwencerem i w trybie 16-BIT.)

### 5.4 Nastrój instrument (tryb 16-bit)

Domyślnie (zegar NORMAL) syntezator gra w wysokim rejestrze, a wysokie dźwięki są
nieco rozstrojone. Aby uzyskać dokładny, czysty strój na całej klawiaturze:

1. Wybierz **CLOCK**.
2. Ustaw na **16-BIT**.

Teraz klawiatura jest nastrojona do stroju koncertowego i utrzymuje czysty strój
nawet w wysokim rejestrze. Kompromisy: tryb 16-bit gra **dwa dźwięki naraz**
zamiast czterech, a **HP FILTER, GLIDE, DRUM i RHYTHM w nim nie działają** — gdy
CLOCK jest ustawiony na 16-BIT, ich etykiety są **przekreślone**. (LFO, PITCH ENV
i DETUNE nadal działają.) Wróć do **NORMAL**, by mieć jaśniejsze, 4-głosowe brzmienie
domyślne.

**Chcesz też perkusję?** Przestaw CLOCK o krok dalej, na **MIXED**: zostaje jeden
idealnie nastrojony głos 16-bitowy, a **DRUM** i **RHYTHM** znów działają
(przekreślone są tylko HP FILTER i GLIDE). Gra jeden dźwięk naraz.

### 5.5 Solo z glissandem (portamento)

**Portamento** sprawia, że każdy nowy dźwięk *zsuwa się* z poprzedniego.

1. Wybierz **GLIDE** (na stronie 2, FX / Patch — Tab raz, albo `G`).
2. Zwiększ do **6–10**.
3. Zagraj dźwięk, potem kolejny — wysokość płynnie się przesuwa. Duże skoki
   przesuwają się szybko, małe łagodnie, a drugi dźwięk nie jest atakowany od
   nowa (legato). (Przy włączonym glissandzie syntezator gra jeden dźwięk naraz,
   jak klasyczne mono-solo.)
4. Ustaw GLIDE na **0**, by wrócić do zwykłych, natychmiastowych dźwięków.

(GLIDE działa w trybach NORMAL i 15 kHz; w 16-BIT jest przekreślony i nic nie
robi.)

### 5.6 Arpeggia

Przytrzymaj jeden klawisz i pozwól syntezatorowi grać powtarzający się wzór
akordu.

1. Wybierz **ARPEGGIO** (strona 1, Voice — skrót `A`) i zwiększ do **8**.
2. **Przytrzymaj** klawisz — usłyszysz 4-dźwiękowe arpeggio zbudowane na tym
   dźwięku. Wyższe ARPEGGIO = szybciej.
3. Wybierz **ARP MODE** (tuż obok na stronie 1 — `Shift+A`) i wypróbuj wzory.
   Gałka pokazuje numer: **0** = w górę, **1** = w dół, **2** = molowy,
   **3** = skok o oktawę.
4. Ustaw ARPEGGIO na **0**, by grać normalnie.

### 5.7 Rozjaśnij brzmienie (filtr górnoprzepustowy)

**HP FILTER** usuwa niskie częstotliwości, ścieniając i rozjaśniając brzmienie.

1. Wybierz **HP FILTER** (strona 2, FX / Patch — skrót `H`).
2. Zwiększaj — brzmienie staje się coraz cieńsze i jaśniejsze.
3. Ustaw na **0**, by wyłączyć filtr.

(Filtr działa w trybach NORMAL oraz 15 kHz, nie w 16-BIT. Gdy jest włączony,
syntezator gra **dwa dźwięki naraz** — oba przefiltrowane — bo dwa kanały służą
za zegar filtra; przy włączonej również perkusji gra jeden dźwięk naraz. Jeśli
włączysz filtr lub perkusję, trzymając dźwięk, zostanie on uderzony ponownie na
wolnym kanale i gra dalej.)

### 5.8 Dodaj perkusję

Jest osobny głos perkusyjny z trzema brzmieniami. Najpierw go **włącz**, potem
**wyzwól**.

1. Wybierz **DRUM** (strona 3, Sequencer — `Shift+D`) i zwiększ do **8**. To
   włącza perkusję i ustawia, jak długo wybrzmiewa każde uderzenie. (Samo w sobie
   nic jeszcze nie robi — trzeba je *wyzwolić*.) Gdy DRUM jest włączony, perkusja
   zatrzymuje jeden kanał dla siebie, więc na melodię zostają trzy głosy zamiast
   czterech.
2. **Naciskaj klawisz `1`** — przy każdym naciśnięciu dostajesz uderzenie
   werbla. **`4`** to stopa (niskie tąpnięcie o opadającej wysokości), a **`8`**
   to hi-hat (jasny i krótki). Przy wyżej ustawionym DRUM uderzenia wybrzmiewają
   dłużej; nisko — są krótkie i suche.

**Chcesz automatyczny rytm?**
3. Wybierz **RHYTHM** (też na stronie 3 — `Shift+H`) i zwiększ. Teraz werbel
   pulsuje sam, w tempie regulatora **TEMPO**. Wyższy RHYTHM = częstsze uderzenia.
   Ustaw RHYTHM na **0**, by zatrzymać automatyczny rytm. Gdy gra sekwencja,
   RHYTHM liczy jej kroki, więc rytm trzyma się Twojej pętli i startuje razem z
   nią po naciśnięciu START.

> Jeśli zwiększysz DRUM (albo RHYTHM) i nic nie słyszysz: pamiętaj, że **DRUM
> musi być powyżej 0**, żeby w ogóle włączyć perkusję, i nadal potrzebujesz
> wyzwalacza — naciśnij `1`, `4` lub `8`, albo zwiększ RHYTHM, albo wpisz to do sekwencera
> (następna sekcja).

### 5.9 Nagraj sekwencję (sekwencer)

Sekwencer nagrywa 16-krokową pętlę. Sterują nim klawisze konsoli:

- **START** = odtwarzanie / stop
- **SELECT** = nagrywanie

Przejdź na **stronę 3, Sequencer** (naciśnij Tab dwa razy albo wybierz
TEMPO/DRUM/RHYTHM), żeby zobaczyć siatkę kroków. Każdy krok pokazuje glif: **♪**
dźwięk, **`-`** przedłużenie (tie), **`·`** pauza, a **↓** oznacza aktualnie
grany krok. Drugi rząd pod spodem to ścieżka perkusji (zob. 5.10).

**TEMPO** podawane jest w uderzeniach na minutę: gałka przechodzi przez 30, 40,
50 … 160, 180, 200 BPM i pokazuje tę liczbę (na początku 110). Każdy krok siatki
to szesnastka, więc cztery kroki dają jedno uderzenie (ćwierćnutę), a 16 kroków
— jeden takt.

**Najprostszy sposób — zagraj na żywo (nagrywanie w czasie rzeczywistym):**
1. Naciśnij raz **SELECT** (to, co już jest w sekwencji, zostaje — jeśli chcesz
   zacząć od zera, najpierw naciśnij **Shift+`<`**). Usłyszysz **nabicie na jeden
   takt**: cztery kliknięcia, po jednym na uderzenie, pierwsze wyższe. Nagrywanie
   zaczyna się od kroku 0 zaraz po czwartym uderzeniu. (To, co zagrasz podczas
   nabicia, nie jest nagrywane — z wyjątkiem dźwięku zagranego tuż przed
   krokiem 0, który liczy się jako krok 0.)
2. **Graj dźwięki** na klawiaturze — każdy trafia na **najbliższy** krok, więc
   zagrany odrobinę za wcześnie lub za późno i tak ląduje tam, gdzie chciałeś.
   Dopóki nagrywanie jest uzbrojone, **metronom** klika na każde uderzenie
   (pierwsze uderzenie taktu jest wyższe).
3. Naciśnij **SELECT** ponownie, by zatrzymać nagrywanie. Pętla gra dalej.
4. Naciśnij **START**, by zatrzymać odtwarzanie (i ponownie, by wznowić). Dostrój
   **TEMPO** wedle uznania.

Dopóki nagrywanie jest uzbrojone, pętla kręci się dalej, a granie w kolejnych
przebiegach **dogrywa** dźwięki do sekwencji (overdub), więc możesz budować ją
warstwami: nowo uderzony dźwięk zastępuje to, co było na danym kroku, a
przytrzymany dźwięk wypełnia tylko puste kroki. Późniejsze ponowne naciśnięcie
SELECT **dogrywa na to, co już masz** — jeśli pętla gra, toczy się dalej bez
restartu i bez nabicia. Żeby wyczyścić sekwencję i zacząć od nowa, naciśnij
**Shift+`<`** (klawisz CLEAR Atari).

Kliknięcia pochodzą z wbudowanego głośniczka konsoli Atari (tego od kliknięć
klawiszy, słyszalnego razem z dźwiękiem telewizora), a nie z układu dźwiękowego
POKEY, więc metronom nie zabiera żadnego głosu. Gdy nagrywanie nie jest
uzbrojone, kliknięć nie ma.

Możesz też trzymać dźwięk na żywo nad grającą pętlą — sekwencja go nie ucina, a
Twoje granie nie wycisza sekwencji.

**Sposób precyzyjny — krok po kroku (wpisywanie krokowe):**
1. Naciśnij **SELECT**, by uzbroić nagrywanie, a potem **START**, by *zatrzymać
   zegar*.
2. Teraz każdy naciśnięty klawisz wypełnia **jeden krok** i przechodzi do
   następnego. Buduj melodię dźwięk po dźwięku. Klawisz perkusji (`1`, `4`,
   `8`) wypełnia krok tym uderzeniem, bez dźwięku. **Spacja** wstawia pauzę (pusty
   krok), a **Backspace** usuwa ostatni krok (linia podpowiedzi pokazuje
   `SPACE=REST  BKSP=UNDO  OPTION=ACCENT`). Jeśli sekwencja ma już kroki, wpisywanie
   zaczyna się za ostatnim z nich.
3. Naciśnij **START**, by odtworzyć sekwencję.

### 5.10 Dodaj ścieżkę perkusji do sekwencji

Sekwencja ma drugą ścieżkę przeznaczoną tylko na perkusję, więc jeden krok może
zawierać dźwięk **i** uderzenie perkusji. Na siatce to rząd pod dźwiękami:
**`S`** = werbel, **`K`** = stopa, **`H`** = hi-hat. Perkusję możesz dograć w tym
samym nagraniu co melodię albo w kolejnym (ponowne uzbrojenie zachowuje to, co
nagrałeś):

1. Najpierw zwiększ **DRUM** (jest tuż obok, na stronie Sequencer).
2. Naciśnij **SELECT** i w pierwszym przebiegu zagraj melodię.
3. **Nie rozbrajaj nagrywania** i w następnym przebiegu **naciskaj `1` (werbel),
   `4` (stopa) albo `8` (hi-hat) na tych uderzeniach, na których chcesz mieć
   perkusję.** Trafiają na ścieżkę perkusji, więc nie kasują dźwięków, które już
   są na tych krokach.
4. Zatrzymaj nagrywanie (**SELECT**). Odtwórz (**START**) — melodia i perkusja
   grają razem z jednej pętli.

**Shift+`<`** (CLEAR) czyści obie ścieżki. Przy wpisywaniu krokowym **Backspace**
usuwa i dźwięk, i perkusję kasowanego kroku.

**Dodaj pulsu — SWING.** Wybierz **SWING** na stronie Sequencer (`Shift+N`) i
zwiększaj go, gdy sekwencja gra. Co drugi krok przychodzi teraz odrobinę
później, przez co sztywna pętla zaczyna „bujać”. Około 10 to klasyczne
triolowe bujanie; 0 (pokazywane jako OFF) to gra równa. SWING należy do
sekwencji, a nie do brzmienia, więc presety go nie zmieniają.

**Wyróżnij niektóre dźwięki — akcenty.** Podczas nagrywania (obojętnie którym
sposobem) **trzymaj OPTION, grając dźwięk**, aby oznaczyć ten krok jako
akcentowany. Gdy sekwencja ma choć jeden akcent, akcentowane dźwięki grają z
pełną głośnością VOLUME, a pozostałe nieco ciszej, więc akcenty się wybijają.
Akcentowane kroki są narysowane w negatywie w rzędzie perkusji na siatce. (Gdy
nagrywanie jest uzbrojone, OPTION oznacza akcenty, a nie podtrzymuje dźwięków.)

**Zmień tonację w locie — transpozycja.** Uruchom sekwencję i naciśnij **`X`**:
w wierszu transportu pojawi się `XPOSE 00`. Teraz klawisze pianina nie grają —
każdy **przesuwa całą sekwencję** na ten dźwięk: `Q` to tonacja oryginalna, `E`
to cztery półtony wyżej, `T` siedem i tak dalej. Z jednego taktu robi się cały
ciąg akordów. Naciśnij `X` jeszcze raz, by odzyskać klawisze; sekwencja zostaje
tam, gdzie ją ustawiłeś, więc możesz grać na niej melodię. CLEAR albo uzbrojenie
nagrywania przywraca tonację oryginalną.

### 5.11 Zapisz i przywołaj brzmienia (presety)

Są **4 sloty presetów**, wstępnie wypełnione brzmieniami startowymi (INIT, PAD,
LEAD, ARP). Brzmienie, które słyszysz po włączeniu, to slot 0, INIT.

**Wczytaj preset:**
1. Wybierz **PRESET** (strona 2, FX / Patch — `Shift+P`).
2. Kręć w lewo/prawo, by wybrać slot (0–3) — brzmienie zmienia się w chwili, gdy
   trafisz na slot. Wypróbuj wszystkie.

**Zapisz własne brzmienie do slotu:**
1. Ustaw brzmienie, które Ci się podoba (dowolnymi regulatorami powyżej).
2. Wybierz **PRESET** i wskaż slot, który chcesz nadpisać.
3. **Naciśnij przycisk fire (ogień) na joysticku** (albo **Return**) — bieżące
   brzmienie zostaje zapisane w tym slocie.

Teraz możesz w każdej chwili do niego wrócić, wybierając ten slot. Slot
zapamiętuje wszystkie regulatory oprócz samego PRESET i SWING — także TEMPO, DRUM i
RHYTHM.

**Trzymaj presety na dysku.** Sloty są w pamięci, więc znikają po wyłączeniu
Atari. Gdy zaznaczony jest **PRESET**:
- **Shift+S** zapisuje wszystkie cztery sloty **oraz sekwencję** (razem ze
  SWING i akcentami) do pliku `D:SYNTH.PRE`;
- **Shift+G** wczytuje je z powrotem (wybrany slot od razu gra).

Pole PRESET mignie napisem `WROTE` (zapisano), `READ` (wczytano) albo `ERROR`
(błąd). Potrzebna jest stacja dysków i DOS (np. uruchom DOS 2.5 i z niego wczytaj
syntezator). Na czas pracy stacji dźwięk na chwilę milknie. Bez dysku zobaczysz
po prostu `ERROR` — sloty zostają bez zmian. Plik `SYNTH.PRE` zapisany starszą
wersją nadal się wczytuje (bez sekwencji — ta w pamięci zostaje); brzmienia z
najstarszych plików dostają LFO DEST = PITCH, LFO SHAPE = TRIANG i
PITCH ENV = OFF.

### 5.12 Zagraj utwór i kręć gałkami

Syntezator może grać utwór, podczas gdy **Ty** grasz na syntezatorze. Utwory
to pliki na dysku (`.SNG`); dysk demo zawiera klasykę.

1. Uruchom syntezator z dysku z utworami (potrzebny jest DOS — zob. README).
   Przejdź na **stronę sekwencera** (naciskaj **Tab**, aż zobaczysz siatkę
   kroków) i wybierz **SONG** w dolnym wierszu (`Shift+G` — chyba że zaznaczony
   jest PRESET: wtedy Shift+G wczytuje presety z dysku). Stacja zaszumi:
   syntezator czyta listę utworów.
2. Kręć **SONG** w prawo, by przewijać nazwy — **TURCA** to *Rondo alla
   Turca* Mozarta. Zatrzymaj się na utworze i odczekaj sekundę: wczyta się
   (brzmienie zmieni się na brzmienie utworu). **Return** wczytuje od razu.
3. Naciśnij **START**. Melodia gra z linią basu. Ponowne **START** ją
   zatrzymuje.

A teraz najlepsze — **melodia gra Twoim bieżącym brzmieniem**. W trakcie gry:

- Wróć Tabem na stronę Voice i zmień **WAVEFORM** na BUZZ, potem GRIT.
- Podkręć **LFO DEPTH** (vibrato) albo **PITCH ENV** („zap” na każdej nucie).
- Ustaw długie **RELEASE**, a nuty zaczną się ze sobą zlewać.
- Zmień **TEMPO**, żeby przyspieszyć lub zwolnić utwór, **OCTAVE**, żeby
  przesunąć melodię.
- Graj na klawiaturze razem z utworem.

**BASS** (obok SONG, skrót `B`) ustawia głośność basu; **OFF** go wyłącza.

**Ustaw utwór po swojemu i zachowaj to.** W trakcie gry kręć gałkami, aż
brzmienie Ci się spodoba (WAVEFORM, LFO, obwiednia, VOLUME, BASS…), potem wybierz
**SONG** i naciśnij **Shift+S**: plik utworu na dysku zapamięta Twoje brzmienie (i
ścieżkę perkusji z Twojej sekwencji, jeśli ją zrobiłeś). SONG mignie napisem
**SAVED**; przy następnym wczytaniu utwór zabrzmi tak, jak go zostawiłeś.

**Perkusja z KING lub TURCA:** te dwa utwory mają rytm perkusji. Przełącz
**CLOCK** na **MIXED** w trakcie gry, a usłyszysz melodię z perkusją zamiast linii
basu (MIXED nie ma basu: na Atari bas da się zagrać czysto tylko w 16-BIT).
Powrót do **16-BIT** daje melodię z basem.

Na dysku demo jest osiem utworów: **AIR** (*Aria* Bacha), **KING** (*W
grocie Króla Gór* Griega, przyspieszające jak w oryginale), **NACHT** (*Eine
kleine Nachtmusik* Mozarta), **NOCTUR** (*Nokturn* op. 9 nr 2 Chopina),
**SPRING** i **WINTER** (Vivaldi), **TOCCAT** (*Toccata d-moll* Bacha,
brzmieniem organów) i **TURCA** (*Rondo alla Turca* Mozarta). Każdy gra w
zapisanej tonacji i czysto (każda nuta w granicach około setnej części
półtonu), z melodią oktawę niżej niż w nutach (na Atari brzmi to cieplej). Każdy przynosi własne brzmienie — a
potem możesz je dowolnie zmieniać.

Jeśli SONG pokazuje **NODISK**, syntezator nie znalazł stacji dysków (`D:`);
**NONE** znaczy, że na dysku nie ma utworów. Zmieniłeś dysk? Ustaw SONG na
**OFF** i naciśnij **Return**, by wczytać listę ponownie.

**Własne utwory.** Plik MIDI można zamienić na plik utworu na PC (zob. README,
„MIDI song player”); skopiuj go na dysk, a pojawi się na liście.

---

## 6. Ściąga ze sterowaniem

**Klawiatura — granie**
- `Q W E R T Y U I O P` — białe dźwięki (C D E F G A B C D E)
- `2 3 5 6 7 9 0` — czarne dźwięki (krzyżyki)
- `1` / `4` / `8` — uderzenie perkusji: werbel / stopa / hi-hat (wymaga DRUM > 0)
- `<` / `>` (bez Shift) — OCTAVE w dół / w górę, z dowolnego miejsca
- `X` — włącz / wyłącz tryb TRANSPOSE (klawisz przesuwa wtedy grającą sekwencję)
- **HELP** albo **`?`** — pokaż wszystkie klawisze na ekranie (dowolny klawisz
  wraca do panelu)

**Klawiatura — nawigacja (działa bez joysticka)**
- Klawisze strzałek — góra/dół wybierają regulator, lewo/prawo regulują
  (odwzorowują joystick)
- **Tab** / **Shift+Tab** — przeskocz na następną / poprzednią stronę
- **Return** — zapisz do wybranego slotu presetu (gdy zaznaczony jest PRESET)
- **Shift+S** / **Shift+G** — zapisz / wczytaj wszystkie sloty presetów na / z
  dysku (gdy zaznaczony jest PRESET)
- **Shift+`<`** (CLEAR) — wyczyść sekwencję (dźwięki i perkusję)
- **Spacja** / **Backspace** — przy wpisywaniu krokowym: wstaw pauzę / usuń
  ostatni krok
- **Podkreślona litera** regulatora od razu na niego przeskakuje (Shift+litera dla
  tych, których litera jest też narysowana w negatywie), np. `V`→VOLUME,
  `C`→CLOCK, `A`→ARPEGGIO, `H`→HP FILTER, `F`→LFO DEST, `Shift+W`→WAVEFORM,
  `Shift+T`→TEMPO, `Shift+E`→LFO SHAPE, `Shift+I`→PITCH ENV, `Shift+N`→SWING,
  `Shift+G`→SONG, `B`→BASS (gdy zaznaczony jest PRESET, Shift+G wczytuje
  presety z dysku)
- **Return** na **SONG** — wczytuje pokazany utwór; na OFF ponownie czyta listę
  utworów z dysku
- **Shift+S** na **SONG** — zapisuje bieżące brzmienie do wczytanego utworu

**Joystick (port 1)**
- Góra / Dół — wybierz regulator (podświetlenie się przesuwa; strony przeskakują
  automatycznie)
- Lewo / Prawo — zmniejsz / zwiększ wybrany regulator (autopowtarzanie przy
  przytrzymaniu)
- Fire (ogień) — zapisz bieżące brzmienie do wybranego slotu presetu (gdy
  zaznaczony jest PRESET)

**Wiosełko / paddle (port 1)**
- Obrót — ustawia bezpośrednio wybrany regulator (do oporu w prawo = maksimum)

**Klawisze konsoli**
- START — odtwarzanie / stop sekwencera
- SELECT — nagrywanie sekwencera (w czasie rzeczywistym, zachowuje sekwencję; gdy
  sekwencer stoi, najpierw nabija jeden takt; po uzbrojeniu naciśnij START, by
  wpisywać krokowo)
- OPTION — pedał sustain (przytrzymaj, by dźwięki wybrzmiewały); gdy nagrywanie
  jest uzbrojone: przytrzymaj, by **zaakcentować** nagrywany dźwięk

**Trzy strony panelu** (Tab przełącza, albo przewijaj w górę/dół)
- Strona 1 — Voice: WAVEFORM, VOLUME, OCTAVE, CLOCK, LFO RATE, LFO DEPTH, ATTACK,
  DECAY, SUSTAIN, RELEASE, ARPEGGIO, ARP MODE
- Strona 2 — FX / Patch: DETUNE, HP FILTER, GLIDE, PRESET, LFO DEST, LFO SHAPE,
  PITCH ENV
- Strona 3 — Sequencer: TEMPO, DRUM, RHYTHM, SWING, SONG, BASS (+ siatka kroków:
  dźwięki i ścieżka perkusji)

---

## 7. Rozwiązywanie problemów / FAQ

**Pokręciłem gałką (DRUM / RHYTHM), ale nic nie słyszę.**
Perkusja wymaga **DRUM powyżej 0**, żeby była włączona, *oraz* wyzwalacza:
naciśnij `1`, `4` lub `8`, zwiększ **RHYTHM**, by mieć automatyczny rytm, albo wpisz
ją do sekwencera. Sam DRUM ustala tylko, jak brzmi uderzenie.

**Nie mogę zagrać akordu, trzymając kilka klawiszy.**
Klawiatura Atari rozpoznaje tylko jeden klawisz naraz. Graj dźwięki szybko po
sobie albo przytrzymaj **OPTION** (pedał sustain) i je naciskaj — będą
wybrzmiewać razem.

**Dźwięki brzmią za wysoko / trochę fałszują.**
To domyślny zegar NORMAL (gra w wysokim rejestrze, a jego strój jest nieco
niedokładny). Ustaw **CLOCK** na **16-BIT**, by mieć dokładny, czysty strój.

**Niektóre regulatory są przekreślone.**
Jesteś w trybie 16-BIT: HP FILTER, GLIDE, DRUM i RHYTHM w nim nie działają. Przełącz
CLOCK z powrotem na NORMAL albo 15 KHZ, by z nich korzystać.

**Naraz brzmi mniej dźwięków, niż się spodziewałem.**
DETUNE (unisono) zajmuje dwa głosy na dźwięk, DRUM zatrzymuje jeden kanał dla
siebie, HP FILTER używa dwóch kanałów jako zegara, a 16-BIT łączy kanały w pary.
Każde z nich zmniejsza liczbę dźwięków, które mogą brzmieć jednocześnie.

**Jak zacząć sekwencję od nowa?**
Naciśnij **Shift+`<`** (CLEAR). SELECT nigdy niczego nie kasuje — tylko dogrywa
na to, co już jest (zob. 5.9 / 5.10).

**Moja melodia gra, ale przytrzymany dźwięk ciągle się ponawia / klika w pętli.**
Trzymaj dźwięk dłużej podczas nagrywania — przytrzymane dźwięki zapisują się jako
jedno uderzenie plus „przedłużenia” (ties), więc wybrzmiewają płynnie. Bardzo
krótkie przerwy między dźwiękami mogą brzmieć szarpiąco; to normalne.

**Nie mogę znaleźć regulatora.**
Wychylaj dalej w górę albo w dół — zaznaczenie przewija przez *wszystkie* regulatory
na wszystkich trzech stronach i zawija się. Patrz na podświetloną (w negatywie)
etykietę — albo po prostu naciśnij skrót literowy regulatora, by od razu na niego
przeskoczyć.

**Nacisnąłem SELECT i słychać tylko kliknięcia — nic się jeszcze nie nagrywa.**
To nabicie: cztery kliknięcia (jeden takt), po których nagrywanie rusza od
kroku 0. Żeby nagrywać bez nabicia, najpierw uruchom pętlę klawiszem **START**,
a dopiero potem naciśnij SELECT — nagrywanie włączy się od razu.

**Podczas nagrywania słyszę kliknięcia.**
To metronom — jedno kliknięcie na uderzenie, dopóki nagrywanie jest uzbrojone.
Naciśnij SELECT ponownie, by je rozbroić, a kliknięcia ustaną.

**LFO DEST jest ustawiony na FILTER, ale nic się nie dzieje.**
LFO przesuwa HP FILTER, więc **HP FILTER musi być powyżej 0** (LFO DEPTH też).
Nie działa to w 16-BIT, gdzie filtr jest wyłączony.

**Pokręciłem wiosełkiem i regulator przeskoczył.**
Wiosełko ustawia aktualnie podświetlony regulator w pozycji swojej gałki. Gdy go
nie ruszasz (albo je odłączysz), nic nie robi.

**Zmiana OCTAVE nie zmieniła dźwięku, który już gra.**
Oktawa wpływa tylko na *następny* zagrany dźwięk; dźwięki już wybrzmiewające
zachowują swoją wysokość.

**OCTAVE nie idzie wyżej niż +0.**
W trybach NORMAL i 15 KHZ 8-bitowe strojenie nie zagra wyższych dźwięków czysto,
więc OCTAVE zatrzymuje się tam na +0. Ustaw **CLOCK** na **16-BIT**, by sięgnąć
+1 i +2.

**Nagrana perkusja nie gra.**
Nagrane uderzenia widać jako `S`, `K`, `H` w rzędzie pod dźwiękami. Brzmią tylko
wtedy, gdy **DRUM > 0**, i nie w trybie 16-BIT.

---

## 8. Wskazówki

- **Graj podczas kręcenia.** Przytrzymaj dźwięk (albo użyj OPTION) i reguluj
  gałkę, by na żywo słyszeć, co robi.
- **Zacznij od presetu.** Wczytaj slot, który Ci się podoba (5.11), a potem
  modyfikuj od niego.
- **Na czyste solo:** zegar 16-BIT + odrobina LFO DEPTH dla dokładnego stroju. Na
  jaśniejsze albo ślizgające się solo zostań przy zegarze NORMAL i dodaj HP FILTER
  albo GLIDE (żaden z nich nie działa w 16-BIT).
- **Na szarpnięcie albo tom:** krótka obwiednia (5.1) plus trochę PITCH ENV.
- **Na pad:** wolny ATTACK i RELEASE, wysoki SUSTAIN, odrobina DETUNE,
  przytrzymane przez OPTION.
- **Zbuduj groove:** nagraj krótką melodię (5.9) i, nie rozbrajając nagrywania,
  dograj ścieżkę perkusji (5.10); ustaw TEMPO i niech pętla gra, a Ty graj do
  tego na wierzchu.
- **Zgubiłeś brzmienie, które miałeś?** Jeśli zapisałeś je do presetu (5.11), po
  prostu ponownie wybierz ten slot.

Baw się dobrze!
