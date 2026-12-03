# Screenshots til GitHub

Jeg ville bruge **Vagtcentralen som forsidebillede**. Den viser på ét billede, hvad tabletten gør. Tag højst fire billeder, så README'en ikke bliver lang.

| Fil | Hvad der skal være med |
| --- | --- |
| `docs/screenshots/dispatch.png` | Vagtcentral → Livekort. Vis to patruljer, én aktiv hændelse uden patrulje, og tællerne øverst. |
| `docs/screenshots/personkort.png` | Ét personkort med RP-navn, portræt og en tilknyttet sag. Brug en testkarakter. |
| `docs/screenshots/politiskole.png` | Politiskolen → Uddannelseskort set som elev. Vis fx to godkendte moduler og ét, der stadig mangler. |
| `docs/screenshots/certifikat.png` | Ét færdigt MC-certifikat. Vis beviset, ikke opsætningsformularen. |

### I FiveM

Brug en testserver og opret data kun til billederne. Åbn tabletten i 1920 × 1080, og brug **Win + Shift + S**. Beskær til tabletrammen, uden at skære titler eller filterknapper af. Gem som PNG. Skjul chat, andre overlays, serveradresser, Discord-links og rigtige spiller-id'er.

### Uden FiveM

Browserdemoen bruger opdigtede data og markerer billedet med **DEMO · TESTDATA**. Den viser ikke et kørt FiveM-miljø.

Åbn mappen `am_police_tablet` i terminalen. Hvis Python er installeret på Windows:

```powershell
py -m http.server 8080 --bind 127.0.0.1
```

Åbn derefter én visning ad gangen i din browser:

- `http://127.0.0.1:8080/web/index.html?view=dispatch`
- `http://127.0.0.1:8080/web/index.html?view=person`
- `http://127.0.0.1:8080/web/index.html?view=education`
- `http://127.0.0.1:8080/web/index.html?view=certificates`

Du kan også åbne `web/index.html` direkte og klikke dig rundt. Brug FiveM, hvis du vil vise det native 3D-look fra et personkort. Demoen kan ikke vise GTA-figurer.

### Læg billederne i README

Upload billederne til `docs/screenshots/`. Sæt forsidebilledet lige under introen og resten under en kort **Screenshots**-overskrift. Slet linjen for et billede, du ikke bruger:

```md
![Vagtcentral med opkald og patruljer](docs/screenshots/dispatch.png)
![Personkort med tilknyttede sager](docs/screenshots/personkort.png)
![Elevens uddannelseskort](docs/screenshots/politiskole.png)
![Eksempel på et MC-certifikat](docs/screenshots/certifikat.png)
```
