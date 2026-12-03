# Politi Tablet

Dansk polititablet til FiveM. Lavet til RP-servere, der vil samle opkald, patruljer, personkort og politiskole ét sted.

![Vagtcentralens livekort med patruljeoversigt og aktive opkald](docs/screenshots/dispatch.png)

*Billedet viser tabletten med et lokalt kort. Downloaden kommer med koordinatnet som standard.*

- **Vagtcentral:** Se aktive opkald, hvem der mangler en patrulje, og hvilke enheder der er ledige.
- **Personkort:** Søg på en karakter, se seneste gemte look og tilknyttede sager og certifikater.
- **Politiskole:** Planlæg træning, godkend moduler, og udsted et skolecertifikat ved bestået eksamen.
- **Ansøgninger:** Lav egne spørgsmål, sæt adgangskrav, og giv tabletroller uden at ændre FiveM-job eller rang.

## Installation

Kræver `oxmysql`, OneSync og et framework. ESX, QBCore og Qbox er de oplagte valg. vRP, standalone og egne frameworks kan kræve tilpasning.

1. Læg mappen `am_police_tablet` i dine resources. Behold mappenavnet.
2. Sæt politijob, elevrang og øverste rang i `config.lua`.
3. Start resourcen efter dit framework og `oxmysql`:

   ```cfg
   ensure oxmysql
   # Udskift es_extended med dit eget framework.
   ensure es_extended
   ensure am_police_tablet
   ```

Der oprettes tabeller ved opstart. Se [opsætning](docs/CONFIG.md), hvis din databasebruger ikke har rettigheder til det, eller hvis du vil bruge radio og Discord.

**Insert** eller **/mdt** åbner tabletten. Betjente får MDT, og elever får Politiskolen. Spillere uden adgang får ingen besked, når de trykker Insert.

## Screenshots

**Forside**

![Forsiden med sagsoversigt, efterlysninger og enheder på vagt](docs/screenshots/forside.png)

**Sager og ansøgninger**

![Opret sag med beskrivelse og sigtelser](docs/screenshots/opret-sag.png)

![Opret ansøgningsopslag med rollekrav og spørgsmål](docs/screenshots/ansoegninger.png)

**Certifikater**

![Rediger en certifikatskabelon med live forhåndsvisning](docs/screenshots/certifikatskabelon.png)

<details>
<summary>Se også kameraer og indstillinger</summary>

![Vælg et kamera fra tablettens overvågningsside](docs/screenshots/kameraer.png)

![Indstillinger for layout, faner og visning](docs/screenshots/indstillinger.png)

</details>

## Browserdemo

Åbn `web/index.html` i en browser for at se UI'et med testdata. Der forbindes ikke til en FiveM-server. Se [screenshot-guiden](docs/SCREENSHOTS.md), hvis du vil tage flere billeder.

Projektet er uofficielt. Den offentlige pakke medleverer ikke GTA-kortfiler. Se [kreditering](THIRD-PARTY-NOTICES.md).
