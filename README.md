# <img src="assets/logo-128.png" width="72" alt="" align="center"> Strakaláři

**Omluvenky do Bakalářů a obědy ve Stravě na jednom místě.**
Bezplatná aplikace pro studenty na Windows, macOS, Linux a Android. Stačí stáhnout, přihlásit se a používat.

**[⬇️ Stáhnout nejnovější verzi](https://github.com/DeNdlerX/strakalari/releases)** · [Microsoft Store](https://apps.microsoft.com/detail/9njc9ldmkc3k) · [English version](README.en.md)

<img src="docs/images/today-cs.png" alt="Obrazovka Dnes s čekajícími omluvenkami">

> ⚠️ **Před použitím si přečtěte.** Strakaláři je nezávislý studentský projekt bez vazby na Bakaláře ani Stravu. Jedná **pod vaším vlastním účtem**: omluvenky i objednávky jsou vaše a odeslanou omluvenku nelze vzít zpět. Používejte ji jen se svým účtem a jen tak, jak to dovolují pravidla vaší školy. Bez záruky — viz [Licence a odpovědnost](#licence-a-odpovědnost).

---

## Instalace

1. Otevřete **[Releases](https://github.com/DeNdlerX/strakalari/releases)** a stáhněte soubor pro svůj systém:

   | Systém | Soubor | Co s ním |
   |---|---|---|
   | **Windows** | `Strakalari-Setup-<verze>.exe` | Spusťte instalátor. Administrátor není potřeba. |
   | **macOS** | `Strakalari-<verze>.dmg` | Přetáhněte aplikaci do složky Aplikace. |
   | **Linux** | `Strakalari-<verze>-x86_64.AppImage` | Ve vlastnostech souboru povolte spouštění a spusťte ho. |
   | **Android** | `Strakalari-<verze>-android.apk` | Otevřete soubor v telefonu a povolte instalaci z tohoto zdroje. |

2. Spusťte Strakaláře. **Průvodce** vás provede přihlášením do Bakalářů a Stravy a základním nastavením.
3. Hotovo. Při prvním pohledu na každou obrazovku vám krátký **interaktivní návod** ukáže, co kde je.

> **Windows hlásí „Systém Windows ochránil váš počítač“?** Aplikace nemá placený podpisový certifikát. Klikněte na *Další informace → Přesto spustit*, ale jen u souboru staženého ze stránky Releases výše. Kdo chce, může stažený soubor ověřit proti `SHA256SUMS.txt` u vydání.

> **Na Windows také v Microsoft Storu.** Verze z **[Microsoft Storu](https://apps.microsoft.com/detail/9njc9ldmkc3k)** je podepsaná Microsoftem (bez varování SmartScreen) a aktualizuje se sama. Do Storu chodí jen stabilní verze.
> Přecházíte z instalátoru? Při prvním spuštění si Store verze převezme nastavení, hesla i historii a u staré instalace pozastaví automatizaci. Starou verzi pak můžete odinstalovat.

> **Na telefonu** aplikace obnovuje data, omlouvá a objednává i na pozadí (v oznámeních pak trvale svítí přehled — další hodina, dnešní oběd, počet omluvenek k odeslání a zapnutý budík; co v něm je, nebo celý běh na pozadí, nastavíte v *Nastavení → Běh na pozadí*). Po restartu telefonu nebo po aktualizaci se naplánované obnovování zapne samo, aplikaci otevírat nemusíte. Telefon a počítač nastavení nesdílejí, přihlaste se v každém zvlášť. Automatické omlouvání a objednávání nechte zapnuté jen na jednom zařízení.

## Aktualizace

Když vyjde nová verze, aplikace na ni upozorní. Stáhněte nový instalátor ze stránky [Releases](https://github.com/DeNdlerX/strakalari/releases) a nainstalujte ho přes stávající verzi (v telefonu nový `.apk`). **Nastavení, hesla i historie zůstanou zachovány.**

Verzi z Microsoft Storu aktualizuje samotný Store.

Chcete dostávat i testovací verze dřív než ostatní? V *Nastavení → Diagnostika* přepněte kanál aktualizací na **Beta** (jen u verze ze stránky Releases).

---

## Co umí

- **Dnes** — čekající omluvenky a omluvení jedním klikem: pozdní příchody, odchody, jednotlivé hodiny i celé dny (obrázek nahoře).
- **Rozvrh** — týden jako v Bakalářích, s absencemi, suplováním, odpadlými hodinami a učebnami.
- **Absence** — procenta za každý předmět, varování před limitem, rychlá úprava *Limitů* a *Plánovač*, který spočítá, kolik dní si ještě můžete dovolit vynechat rovnoměrně až do uzávěrky.
- **Známky** — vážené průměry, odhad vysvědčení, výpočet „co potřebuju z příští písemky“ a zkoušení „co kdyby“.
- **Obědy** — týdenní jídelníček, objednání všeho najednou, blacklist ingrediencí a volitelně doporučení od AI.

| Rozvrh | Známky |
|---|---|
| <img src="docs/images/timetable-cs.png" alt="Rozvrh"> | <img src="docs/images/marks-cs.png" alt="Známky"> |
| **Absence** | **Obědy** |
| <img src="docs/images/absences-cs.png" alt="Absence"> | <img src="docs/images/lunches-cs.png" alt="Obědy"> |

<sub>Snímky obrazovky jsou z vymyšlených ukázkových dat.</sub>

A navíc:

- **Automatizace na pozadí** — aplikace může běžet v liště, pravidelně kontrolovat Bakaláře a Stravu a (když jí to dovolíte) sama omlouvat a objednávat.
- **Interaktivní návody** — krátké bubliny vás provedou vším, na co narazíte poprvé. Znovu si je pustíte v *Nastavení → Vzhled → Přehrát návody znovu*.
- **Česky i anglicky**, světlý i tmavý motiv.

### Nic se neodešle bez vašeho vědomí

- Výchozí režim je **S potvrzením**: aplikace se před každou omluvenkou i objednávkou zeptá.
- Tlačítko **Pozastavit automatizaci** (Aktivita, Nastavení, ikona v liště) zastaví všechno naráz.
- Obrazovka **Aktivita** ukazuje každou omluvenku a objednávku, včetně těch neúspěšných. Chyby se nikdy neztratí potichu.

---

## Podporované školy

- **Bakaláři:** jakákoli škola s webovými Bakaláři. **Strava.cz:** jakákoli jídelna.
- **Školní kalendář** (prázdniny, uzávěrky absence, uzávěrka objednávek obědů, převod procent na známky) má zatím hotovou předvolbu pro:

  | Škola | Školní rok |
  |---|---|
  | **GEKOM** | 2026/2027 |

  Chodíte jinam? V průvodci (nebo v *Nastavení → Škola*) zvolte **Jiná škola** a zadejte data své školy. Všechno ostatní funguje stejně.
- **Chcete předvolbu pro svou školu?** Pošlete odkaz na školní kalendář jako [issue](https://github.com/DeNdlerX/strakalari/issues/new), nebo si ji přidejte sami podle [docs/SCHOOL_PRESETS.md](docs/SCHOOL_PRESETS.md).

---

## Něco nefunguje?

Aplikace čte webové stránky Bakalářů a Stravy, takže ji může rozbít každá jejich změna vzhledu. Když se to stane, dejte nám prosím vědět **i s protokolem**, bez něj chybu skoro nejde najít.

1. Otevřete **Aktivita → Živý protokol** a klikněte na **Kopírovat protokol**. Stejné tlačítko je i v každém chybovém okně.
   Zkopírovaný protokol je **bez hesel, přihlašovacích jmen a vašeho podpisu**, můžete ho rovnou vložit.
2. Založte **[nový issue](https://github.com/DeNdlerX/strakalari/issues/new)** a napište:
   - verzi aplikace (najdete ji v *Aktivitě* nebo v *Nastavení → Diagnostika*),
   - systém (Windows / macOS / Linux),
   - co jste dělali, co se stalo a co jste čekali,
   - a vložte **zkopírovaný protokol**.

<details>
<summary>Kde najdu celé soubory s protokolem?</summary>

Pokud aplikace vůbec nenaběhne, přiložte soubory `log.txt` a `console.log`. Jsou ve složce s daty aplikace:

| Systém | Složka |
|---|---|
| Windows | `%LOCALAPPDATA%\Programs\Strakalari` |
| Windows (Microsoft Store) | `%LOCALAPPDATA%\Packages\DeNdler.Strakali_…\LocalCache\Local\Strakalari` |
| macOS | `~/Library/Application Support/Strakalari` |
| Linux | `~/.config/strakalari` |

Tyto soubory nejsou úplně očištěné a issue jsou veřejné: projděte je a před přiložením smažte jména, adresu školy a všechno osobní.
</details>

## Soukromí

Všechno zůstává ve vašem počítači. Vaše údaje aplikace posílá jen do Bakalářů vaší školy a do Stravy, a do Google Gemini jen tehdy, když si AI doporučení sami zapnete. Autor aplikace k vašim datům přístup nemá. Hesla se ukládají šifrovaně a klíč k nim drží správce přihlašovacích údajů vašeho systému.

---

## Licence a odpovědnost

Distribuováno pod **GNU General Public License v3 (GPLv3)** — viz soubor [`LICENSE`](LICENSE).

Strakaláři nejsou spojeni s tvůrci Bakalářů ani Strava.cz, ani jimi schváleni či podporováni. Software používejte pouze se svými účty a jen tak, jak to dovolují pravidla vaší školy, podmínky užívání Bakalářů a Strava.cz a platné zákony. Jejich ověření je vaší odpovědností. Vše, co aplikace odešle, je odesláno pod vaším účtem. Software je poskytován bez jakékoli záruky a autor **nenese odpovědnost** za případné škody nebo problémy způsobené jeho použitím. Použití na vlastní nebezpečí.

## Pro vývojáře

Sestavení ze zdrojáků, testy, struktura projektu a pravidla pro příspěvky jsou v **[CONTRIBUTING.md](CONTRIBUTING.md)**.

## Podpořte projekt

Strakaláři jsou zdarma. Pokud vám pomáhají a chcete projekt podpořit, můžete přispět:

- **Bitcoin:** `bc1q68x9nnc3m0pjhx5uzdvhlqwejxyzvt74fshprl`
- **Monero:** `85USJDh9qRz9Ut9WDb6fQy7pe4zJCMime68fhbyxhPMzC17L5C5WPHcVRduun9BLVMAmGAJJUAgt6PLG368s3pV6Tp3Zbvo`
