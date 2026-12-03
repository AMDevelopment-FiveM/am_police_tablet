# Opsætning

## Adgang og roller

- `Config.Jobs` er listen over politijobs med adgang til MDT. Standard er `police`.
- `Config.School.studentJobs` og `studentGrades` angiver, hvem der kun får Politiskolen.
- `Config.Career.topGrades` bruges til at åbne skabeloner, ansøgningsopslag og administration af tabletroller. Sæt værdien til den faktiske øverste rang på serveren.
- Behold din eksisterende `group`, hvis du opgraderer. Gruppen bruges til at finde eksisterende sager, roller og øvrige MDT-data.
- Trænere får rollen **Træner** i MDT. En elev skal være online med den korrekte elevrang, når en træner ændrer uddannelseskortet eller registrerer eksamen. Et skolecertifikat ændrer aldrig elevens job eller rang.

## Database og opgradering

Hvis du opgraderer fra `police_tablet`, så stop den gamle resource og skift startlinjen til `ensure am_police_tablet`. Start ikke begge. Andre scripts, der bruger exports fra mappenavnet `police_tablet`, skal pege på `am_police_tablet`. Eventnavne og databasetabeller er uændrede.

Tag backup af den gamle resource og databasen først. Stop resourcen, udskift mappen, og start den igen. Ressourcens tabeller oprettes automatisk, hvis databasebrugeren kan oprette tabeller. Ellers importeres disse filer først:

- `install/database.sql`
- `install/career.sql`
- `install/training.sql`
- `install/certificates.sql`
- `install/education.sql`

Prøv efter installation med en borger, en elev, en betjent og en leder. Kontrollér især, at rollen begrænser adgang, at ældre sager stadig vises, og at bestået eksamen kun giver ét skolecertifikat.

## Radio, karakterlook og kort

- `pma-voice` er valgfrit. Det kræves, hvis MDT skal skifte den faktiske radiokanal.
- `screenshot-basic` er valgfrit til kamerabevis. Det bruges ikke til de gemte karakterlooks.
- Der gemmes ét aktuelt karakterlook pr. karakter. Det omfatter model, tøj og de ansigtsdata, som kan læses fra peden. Skin-menuens egne effekter vises ikke nødvendigvis.
- Kortet bruger som standard et koordinatnet. Hvis du har eget kortmateriale med tilladelse til at bruge det, kan du sætte `Config.Map.useLocalArtwork = true` i kortkonfigurationen og tilføje `web/assets/map.webp` og eventuelt `satellite.webp`. Kontrollér koordinaterne med et synligt punkt i spillet. Uden artwork falder livekort tilbage til koordinatnettet.

## Valgfri Discord-webhook

Tilføj adresserne som serverindstillinger i din private `server.cfg`. Lad dem stå tomme, hvis du ikke bruger funktionen.

```cfg
set police_tablet_discord_training ""
set police_tablet_discord_approved ""
```

Brug **set**, ikke **setr** eller **sets**. Læg ikke webhook-adresser eller din private `server.cfg` på GitHub. Start med to testkanaler. Kun fælles træningsopslag sendes til Discord. Ved ansøgningsgodkendelse sendes opslagets titel og karakterens RP-navn, ikke ansøgningssvar eller tags.
