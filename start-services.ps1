$ErrorActionPreference = "Stop"

$dockerCommand = Get-Command docker -ErrorAction SilentlyContinue
if (-not $dockerCommand) {
    throw "Docker was not found. Install Docker Desktop and ensure docker is on PATH."
}

$uvCommand = Get-Command uv -ErrorAction SilentlyContinue
if (-not $uvCommand) {
    throw "uv was not found. Install uv before starting the services."
}

if (-not (Test-Path (Join-Path $PSScriptRoot ".env"))) {
    throw "The .env file is missing. Create it from .env.example and configure it first."
}

Push-Location $PSScriptRoot
try {
    Write-Host "Checking Docker Desktop..."
    & docker info
    if ($LASTEXITCODE -ne 0) {
        throw "Docker is unavailable. Start Docker Desktop and try again."
    }

    Write-Host "Starting the Compose services required by Airflow..."
    & docker compose up -d airflow-api-server airflow-scheduler airflow-dag-processor
    if ($LASTEXITCODE -ne 0) {
        throw "Docker Compose failed to start the services."
    }

    $healthServices = @(
        "postgres",
        "airflow-db",
        "airflow-api-server",
        "airflow-scheduler",
        "airflow-dag-processor"
    )
    $deadline = (Get-Date).AddMinutes(5)
    $unhealthyServices = @()

    Write-Host "Waiting for Docker services to become healthy..."
    do {
        $unhealthyServices = @()

        foreach ($service in $healthServices) {
            $containerIds = & docker compose ps -q $service
            if ($LASTEXITCODE -ne 0) {
                throw "Could not check the status of Compose service '$service'."
            }

            $containerId = $containerIds | Select-Object -First 1
            if (-not $containerId) {
                $unhealthyServices += "$service (not created)"
                continue
            }

            $containerState = & docker inspect --format '{{.State.Status}}|{{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}}' $containerId
            if ($LASTEXITCODE -ne 0) {
                throw "Could not inspect Compose service '$service'."
            }

            $state = ($containerState -join "").Trim()
            if ($state -like "exited|*") {
                throw "Compose service '$service' exited before becoming healthy: $state"
            }
            if ($state -ne "running|healthy") {
                $unhealthyServices += "$service ($state)"
            }
        }

        if ($unhealthyServices.Count -gt 0) {
            Start-Sleep -Seconds 5
        }
    } while ($unhealthyServices.Count -gt 0 -and (Get-Date) -lt $deadline)

    if ($unhealthyServices.Count -gt 0) {
        throw "Timed out waiting for healthy services: $($unhealthyServices -join ', ')"
    }

    Write-Host "Docker services are healthy."
    Write-Host "Airflow UI: http://localhost:8080"
    Write-Host "Starting FastAPI at http://127.0.0.1:8000 (docs: /docs)."
    Write-Host "The DAG remains manual. Docker services stay running when FastAPI stops."

    & uv run --env-file .env uvicorn src.api:app --reload
    if ($LASTEXITCODE -ne 0) {
        throw "FastAPI stopped with exit code $LASTEXITCODE."
    }
}
finally {
    Pop-Location
}
