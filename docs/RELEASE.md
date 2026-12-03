# Før du udgiver

1. Test pakken på en testserver. Tag billeder med testdata og læg dem i `docs/screenshots/`. Start med ét godt billede af vagtcentralen.
2. Opret et repo, fx `am_police_tablet`, og upload **indholdet** af resource-mappen, så `fxmanifest.lua` og `README.md` ligger i roden. Upload ikke din `server.cfg`, databasebackup, lokale kortfiler eller webhook-links.
3. Vælg først en licens til din egen kode, hvis du vil give andre lov til at bruge, ændre og dele den. At download er gratis vælger ikke en licens for dig. Se [GitHubs guide til repo-licenser](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/customizing-your-repository/licensing-a-repository).
4. Lav en Release med fx tagget `v1.4.0`, hvis det er den version, du faktisk udgiver. Vedhæft ZIP'en med resource-mappen. Behold filen med kreditering og fontlicenserne.
