#Requires -Version 5.0

param(
    [switch]$Reset,
    [string]$AdminEmail = "admin@example.com",
    [string]$AdminPassword,
    [string]$AdminFirstName = "",
    [string]$AdminLastName = ""
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Convert-SecureStringToPlainText {
    param([System.Security.SecureString]$SecureString)

    if (-not $SecureString) {
        return ""
    }

    $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($SecureString)
    try {
        return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr)
    }
    finally {
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)
    }
}

function Test-Docker {
    if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
        throw "Docker CLI was not found. Please install Docker Desktop for Windows and ensure 'docker' is available in PATH."
    }
}

function Invoke-DockerCompose {
    param([string[]]$ComposeArgs)

    Write-Verbose "docker compose $($ComposeArgs -join ' ')"
    docker compose @ComposeArgs
}

function Wait-BackendReady {
    Write-Host "Waiting for backend to become ready..."
    $attempt = 0
    while ($true) {
        $attempt++
        try {
            $code = docker compose exec -T backend curl -s -o /dev/null -w "%{http_code}" http://localhost:8000/api/build
            if ($LASTEXITCODE -eq 0 -and $code) {
                Write-Host "Backend is ready." -ForegroundColor Green
                break
            }
        }
        catch {
            # swallow and retry
        }

        if ($attempt -gt 60) {
            throw "Backend did not become ready within the expected time."
        }

        Start-Sleep -Seconds 5
    }
}

function Ensure-Superuser {
    param(
        [string]$Email,
        [string]$Password,
        [string]$FirstName,
        [string]$LastName
    )

    if (-not $Email) {
        throw "Admin email cannot be empty"
    }

    if (-not $Password) {
        throw "Admin password cannot be empty"
    }

    $composeArgs = @("exec", "-T",
        "--env", "DJANGO_SUPERUSER_EMAIL=$Email",
        "--env", "DJANGO_SUPERUSER_PASSWORD=$Password"
    )

    if ($FirstName) {
        $composeArgs += @("--env", "DJANGO_SUPERUSER_FIRST_NAME=$FirstName")
    }

    if ($LastName) {
        $composeArgs += @("--env", "DJANGO_SUPERUSER_LAST_NAME=$LastName")
    }

    $composeArgs += @(
        "backend",
        "poetry", "run", "python", "manage.py", "shell", "-c",
        "from ciso_assistant.scripts.create_superuser import run; run()"
    )

    Invoke-DockerCompose -ComposeArgs $composeArgs
}

function Initialise-Deployment {
    param(
        [switch]$ResetState,
        [string]$Email,
        [string]$Password,
        [string]$FirstName,
        [string]$LastName
    )

    if ($ResetState) {
        Write-Host "Reset requested. Stopping containers and cleaning state..."
        try {
            Invoke-DockerCompose -ComposeArgs @("down", "-v")
        }
        catch {
            Write-Warning $_
        }
        if (Test-Path "$PSScriptRoot/db") {
            Remove-Item "$PSScriptRoot/db" -Recurse -Force -ErrorAction SilentlyContinue
        }
        if (Test-Path "$PSScriptRoot/caddy_data") {
            Remove-Item "$PSScriptRoot/caddy_data" -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    Write-Host "Pulling container images..."
    Invoke-DockerCompose -ComposeArgs @("pull")

    Write-Host "Starting containers..."
    Invoke-DockerCompose -ComposeArgs @("up", "-d")

    Wait-BackendReady

    Write-Host "Ensuring superuser exists..."
    Ensure-Superuser -Email $Email -Password $Password -FirstName $FirstName -LastName $LastName

    Write-Host "Initialization complete."
    Write-Host "Application is available at https://localhost:8443" -ForegroundColor Green
}

Test-Docker

$scriptRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $scriptRoot

if (-not $AdminPassword) {
    $secure = Read-Host -AsSecureString "Enter admin password"
    $AdminPassword = Convert-SecureStringToPlainText -SecureString $secure
}

Initialise-Deployment -ResetState:$Reset -Email $AdminEmail -Password $AdminPassword -FirstName $AdminFirstName -LastName $AdminLastName
