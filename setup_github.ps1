# setup_github.ps1
# Lance ce script une seule fois pour connecter le projet a GitHub et configurer
# le rendu cloud (GitHub Actions).
#
# Usage : clic-droit > "Executer avec PowerShell"
#         ou dans un terminal : .\setup_github.ps1

$ErrorActionPreference = "Stop"

function Write-Step { param($n, $msg) Write-Host "`n[$n] $msg" -ForegroundColor Cyan }
function Write-Ok   { param($msg)     Write-Host "    OK : $msg" -ForegroundColor Green }
function Write-Info { param($msg)     Write-Host "    -> $msg" -ForegroundColor Yellow }

# ----------------------------------------------------------------
Write-Host ""
Write-Host "====================================================" -ForegroundColor Magenta
Write-Host "   Data en 60s  —  Mise en place GitHub Actions    " -ForegroundColor Magenta
Write-Host "====================================================" -ForegroundColor Magenta

# ---- 0. Prerequis : git installe ?
Write-Step "0" "Verification de Git..."
try {
    $gitVersion = git --version 2>&1
    Write-Ok $gitVersion
} catch {
    Write-Host "ERREUR : Git n'est pas installe." -ForegroundColor Red
    Write-Host "Installe-le depuis https://git-scm.com/download/win puis relance ce script." -ForegroundColor Red
    exit 1
}

# ---- 1. Initialisation git
Write-Step "1" "Initialisation du depot Git local..."
if (Test-Path ".git") {
    Write-Ok "Depot Git deja initialise, on continue."
} else {
    git init
    git branch -M main
    Write-Ok "Depot initialise sur la branche 'main'."
}

# ---- 2. URL du depot GitHub distant
Write-Step "2" "Connexion au depot GitHub distant..."
$existing = git remote get-url origin 2>&1
if ($LASTEXITCODE -eq 0 -and $existing -notlike "*fatal*") {
    Write-Ok "Remote 'origin' deja configure : $existing"
} else {
    Write-Host ""
    Write-Host "    Tu dois d'abord creer un depot GitHub VIDE (sans README, sans licence) :" -ForegroundColor Yellow
    Write-Host "    1. Va sur https://github.com/new" -ForegroundColor Yellow
    Write-Host "    2. Nom suggere : data-en-60s" -ForegroundColor Yellow
    Write-Host "    3. Mets-le en PRIVE (recommande)" -ForegroundColor Yellow
    Write-Host "    4. Ne coche rien d'autre, clique 'Create repository'" -ForegroundColor Yellow
    Write-Host "    5. Copie l'URL SSH ou HTTPS (ex: https://github.com/tonnom/data-en-60s.git)" -ForegroundColor Yellow
    Write-Host ""
    $url = Read-Host "    Colle l'URL ici"
    if (-not $url) { Write-Host "URL vide, abandon." -ForegroundColor Red; exit 1 }
    git remote add origin $url
    Write-Ok "Remote 'origin' configure : $url"
}

# ---- 3. Premier commit et push
Write-Step "3" "Commit initial et push vers GitHub..."
git add .
$status = git status --porcelain
if ($status) {
    git commit -m "feat: initialisation Data en 60s pipeline"
    Write-Ok "Commit cree."
} else {
    Write-Ok "Rien a commiter (deja a jour)."
}
git push -u origin main
Write-Ok "Code pousse sur GitHub."

# ---- 4. Instructions pour les secrets
Write-Step "4" "Configuration des secrets GitHub Actions..."
Write-Host ""
Write-Host "    Tu dois maintenant ajouter tes cles API dans les secrets du depot." -ForegroundColor Yellow
Write-Host "    GitHub ne les voit jamais en clair — elles sont chiffrees." -ForegroundColor Yellow
Write-Host ""

$repoUrl = git remote get-url origin
# Transforme l'URL en URL de secrets (HTTPS ou SSH -> URL web)
$secretsUrl = $repoUrl -replace "\.git$", "" `
                       -replace "git@github\.com:", "https://github.com/" `
                       + "/settings/secrets/actions"

Write-Host "    Ouvre cette page dans ton navigateur :" -ForegroundColor Cyan
Write-Host "    $secretsUrl" -ForegroundColor White
Write-Host ""
Write-Host "    Clique 'New repository secret' pour chaque cle :" -ForegroundColor Yellow
Write-Host ""
Write-Host "    Nom du secret         Valeur" -ForegroundColor White
Write-Host "    --------------------  ----------------------------------------" -ForegroundColor Gray
Write-Host "    GEMINI_API_KEY        ta cle depuis https://aistudio.google.com/apikey" -ForegroundColor White
Write-Host "    ELEVENLABS_API_KEY    ta cle depuis https://elevenlabs.io (optionnel)" -ForegroundColor White
Write-Host ""

$open = Read-Host "    Veux-tu ouvrir la page des secrets maintenant ? (o/n)"
if ($open -eq "o" -or $open -eq "O" -or $open -eq "oui") {
    Start-Process $secretsUrl
}

# ---- 5. Comment lancer le rendu cloud
Write-Step "5" "Comment utiliser le rendu cloud..."
Write-Host ""
Write-Host "    Workflow par video :" -ForegroundColor Yellow
Write-Host ""
Write-Host "    Sur ta machine (sans FFmpeg) :" -ForegroundColor White
Write-Host "      python main.py ideas" -ForegroundColor Gray
Write-Host "      python main.py new <slug> --idea N" -ForegroundColor Gray
Write-Host "      python main.py script <slug>" -ForegroundColor Gray
Write-Host "      # -> relis script.json, corrige si besoin" -ForegroundColor DarkGray
Write-Host "      python main.py approve <slug>" -ForegroundColor Gray
Write-Host "      git add projects\<slug>  &&  git commit -m 'feat: <slug>'  &&  git push" -ForegroundColor Gray
Write-Host ""
Write-Host "    Sur GitHub (onglet Actions) :" -ForegroundColor White
Write-Host "      > 'Rendu cloud'  >  Run workflow  >  entre le slug  >  Go" -ForegroundColor Gray
Write-Host "      -> ~3 min, puis telecharge l'artefact 'video-<slug>'" -ForegroundColor Gray
Write-Host ""
Write-Host "    Apres avoir copie final.mp4 + miniature.jpg dans projects/<slug>/ :" -ForegroundColor White
Write-Host "      python main.py approve <slug>" -ForegroundColor Gray
Write-Host "      python main.py upload  <slug> --publish-at 2026-01-15T18:00:00+01:00" -ForegroundColor Gray
Write-Host ""

# ---- Fin
Write-Host ""
Write-Host "====================================================" -ForegroundColor Magenta
Write-Host "   Configuration terminee !" -ForegroundColor Green
Write-Host "====================================================" -ForegroundColor Magenta
Write-Host ""
