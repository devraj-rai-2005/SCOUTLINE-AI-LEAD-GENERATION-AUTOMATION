**# Fire This Command in the powershell for the testing purpose.**

```
$headers = @{
    "Content-Type" = "application/json"
    "x-lead-secret" = "test_secret_123"
}

$body = @{
    first_name = "Marcus"
    last_name  = "Vance"
    email      = "marcus.test@acmecloud.io"
    company    = "Acme Cloud Infrastructure"
    title      = "Head of DevOps"
    source     = "website_form"
    message    = "We are evaluating options to reduce Kubernetes cluster costs and automate deployment pipelines."
} | ConvertTo-Json

Invoke-RestMethod -Uri "http://localhost:5678/webhook-test/lead-intake" -Method Post -Headers $headers -Body $body
```
