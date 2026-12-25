$script:ErrorFeedbackVocabularyPath = Join-Path $PSScriptRoot '..\references\error-taxonomy-authority.json'

function Get-ErrorFeedbackVocabularyConcept {
    param([Parameter(Mandatory)][string]$PreferredLabel)
    if (-not (Get-Variable -Name ErrorFeedbackVocabulary -Scope Script -ErrorAction SilentlyContinue)) {
        if (-not (Test-Path -LiteralPath $script:ErrorFeedbackVocabularyPath -PathType Leaf)) { throw "Error taxonomy authority is missing: $script:ErrorFeedbackVocabularyPath" }
        $script:ErrorFeedbackVocabulary = Get-Content -LiteralPath $script:ErrorFeedbackVocabularyPath -Raw -Encoding UTF8 | ConvertFrom-Json
    }
    $match = @($script:ErrorFeedbackVocabulary.concepts | Where-Object { [string]$_.preferred_label -eq $PreferredLabel } | Select-Object -First 1)
    if ($match.Count -ne 1) { throw "Controlled error concept is missing or duplicated: $PreferredLabel" }
    return $match[0]
}

function ConvertTo-ErrorFeedbackNormalizedText {
    param([AllowNull()][object]$Value)
    if ($null -eq $Value) { return '' }
    $text = if ($Value -is [System.Array]) { ($Value -join ' ') } else { [string]$Value }
    return (($text.ToLowerInvariant() -replace '[^\p{L}\p{Nd}]+', ' ').Trim() -replace '\s+', ' ')
}

function Get-ErrorFeedbackHash {
    param([Parameter(Mandatory)][string]$Value, [int]$Length = 10)
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $bytes = [Text.Encoding]::UTF8.GetBytes($Value)
        $hex = ([BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-', '')
        return $hex.Substring(0, [Math]::Min($Length, $hex.Length))
    }
    finally { $sha.Dispose() }
}

function Get-ErrorFeedbackStableId {
    param(
        [Parameter(Mandatory)][object]$Report,
        [string]$MetadataPath = ''
    )
    if ($Report.PSObject.Properties['id'] -and [string]$Report.id -match '^ERR-\d{8}-[A-F0-9]{8}$') {
        return [string]$Report.id
    }
    $date = '00000000'
    if ($Report.PSObject.Properties['created_at'] -and $Report.created_at) {
        try { $date = ([datetime]$Report.created_at).ToUniversalTime().ToString('yyyyMMdd') } catch {}
    }
    if ($date -eq '00000000' -and $MetadataPath -match '(?<stamp>\d{8})T\d{6}Z') { $date = $Matches.stamp }
    $identity = @(
        $date,
        (ConvertTo-ErrorFeedbackNormalizedText $Report.module),
        (ConvertTo-ErrorFeedbackNormalizedText $Report.component),
        (ConvertTo-ErrorFeedbackNormalizedText $Report.symptom),
        (Split-Path -Leaf (Split-Path -Parent $MetadataPath))
    ) -join '|'
    return "ERR-$date-$(Get-ErrorFeedbackHash -Value $identity -Length 8)"
}

function Test-ErrorFeedbackUsefulCause {
    param([string]$Value)
    $normalized = ConvertTo-ErrorFeedbackNormalizedText $Value
    return [bool]($normalized -and $normalized -notmatch '^(unknown requires triage|not yet classified|\u672a\u77e5|\u5f85\u6392\u67e5)')
}

function Get-ErrorFeedbackClassification {
    param([Parameter(Mandatory)][object]$Report)

    $module = [string]$Report.module
    $component = [string]$Report.component
    $symptom = [string]$Report.symptom
    $actual = [string]$Report.actual_result
    $features = [string]$Report.features
    $cause = [string]$Report.suspected_causes
    $solutions = [string]$Report.solutions
    $codeLocation = [string]$Report.code_location
    $incidentText = ConvertTo-ErrorFeedbackNormalizedText "$module $component $symptom $actual $features $codeLocation"
    $causeText = ConvertTo-ErrorFeedbackNormalizedText "$incidentText $cause"
    $all = ConvertTo-ErrorFeedbackNormalizedText "$causeText $solutions"

    $family = 'functional-correctness'
    $familyConfidence = 'low'
    if ($incidentText -match '(utf ?8|byte order mark|\bbom\b|encoding|mojibake|unicode|gbk|code ?page|\u7f16\u7801|\u4e71\u7801)') { $family = 'encoding-decoding'; $familyConfidence = 'high' }
    elseif ($incidentText -match '(stream disconnected|tls|ssl|connection reset|connection refused|proxy|dns|http 4\d\d|http 5\d\d|\b503\b|\u7f51\u7edc|\u8fde\u63a5|\u4f20\u8f93)') { $family = 'transport-network'; $familyConfidence = 'high' }
    elseif ($incidentText -match '(\btimeout\b|\btimed out\b|\bhang(?:s|ing)?\b|\bhung\b|\bstall(?:s|ed|ing)?\b|\u8d85\u65f6|\u5361\u4f4f|\u505c\u6ede)') { $family = 'timeout-stall'; $familyConfidence = 'high' }
    elseif ($incidentText -match '(permission|authority|access denied|unauthorized|forbidden|\u6743\u9650|\u62d2\u7edd\u8bbf\u95ee|\u6388\u6743)') { $family = 'authority-permission'; $familyConfidence = 'high' }
    elseif ($incidentText -match '(parse|parser|convertfrom json|invalid json|malformed|serialization|deserialize|schema|\u8bed\u6cd5|\u89e3\u6790|\u5e8f\u5217\u5316|\u683c\u5f0f\u9519\u8bef)') { $family = 'parsing-serialization'; $familyConfidence = 'high' }
    elseif ($incidentText -match '(validation|validator|gate|preflight|assert|\u6821\u9a8c|\u9a8c\u8bc1\u5931\u8d25|\u95e8\u7981)') { $family = 'validation-gate'; $familyConfidence = 'medium' }
    elseif ($incidentText -match '(git|commit|branch|merge|rebase|tag|release note|github|\u7248\u672c\u5e93|\u63d0\u4ea4|\u5206\u652f|\u53d1\u5e03)') { $family = 'git-version-control'; $familyConfidence = 'medium' }
    elseif ($incidentText -match '(path|directory|folder|file not found|filesystem|junction|symlink|\u8def\u5f84|\u76ee\u5f55|\u6587\u4ef6\u7cfb\u7edf)') { $family = 'path-filesystem'; $familyConfidence = 'medium' }
    elseif ($incidentText -match '(stale|state mismatch|checkpoint|save point|lifecycle state|pending event|\u72b6\u6001\u4e0d\u4e00\u81f4|\u9648\u65e7|\u672a\u66f4\u65b0)') { $family = 'state-consistency'; $familyConfidence = 'medium' }
    elseif ($incidentText -match '(lock|race|concurren|duplicate event|already exists|\u5e76\u53d1|\u7ade\u6001|\u9501|\u91cd\u590d\u4e8b\u4ef6)') { $family = 'concurrency-lock'; $familyConfidence = 'medium' }
    elseif ($incidentText -match '(dependency|module not found|command not found|interpreter|runtime|environment|install|\u4f9d\u8d56|\u8fd0\u884c\u65f6|\u73af\u5883|\u5b89\u88c5)') { $family = 'dependency-environment'; $familyConfidence = 'medium' }
    elseif ($incidentText -match '(credential|secret|privacy|private data|token leak|redact|\u51ed\u636e|\u9690\u79c1|\u654f\u611f|\u6cc4\u9732)') { $family = 'privacy-security'; $familyConfidence = 'high' }
    elseif ($incidentText -match '(token usage|cache hit|cache miss|memory usage|storage usage|telemetry|resource ledger|\u8d44\u6e90|\u9065\u6d4b|\u7528\u91cf|\u7f13\u5b58\u547d\u4e2d)') { $family = 'resource-telemetry'; $familyConfidence = 'medium' }
    elseif ($incidentText -match '(documentation|readme|terminology|naming|contract|documented|\u672f\u8bed|\u6587\u6863|\u547d\u540d|\u8bf4\u660e)') { $family = 'documentation-contract'; $familyConfidence = 'medium' }
    elseif ($incidentText -match '(image|figure|render|layout|visual|screenshot|\u56fe\u50cf|\u56fe\u7247|\u6e32\u67d3|\u6392\u7248|\u89c6\u89c9)') { $family = 'ui-rendering'; $familyConfidence = 'medium' }
    elseif ($incidentText -match '(agent|owner|route|capability|skill|child agent|subagent|\u7ecf\u9a8cagent|\u5b50agent|\u529f\u80fd\u5143|\u4fe1\u606f\u5143)') { $family = 'agent-routing-lifecycle'; $familyConfidence = 'medium' }
    elseif ($incidentText -match '(missing|omitted|null|empty|incorrect|wrong|mismatch|\u7f3a\u5c11|\u9057\u6f0f|\u4e3a\u7a7a|\u9519\u8bef|\u4e0d\u4e00\u81f4)') { $family = 'data-quality'; $familyConfidence = 'low' }

    $boundary = 'general-runtime'
    if ($incidentText -match '(powershell|\.ps1|\.psm1|cmdlet|source literal)') { $boundary = 'powershell-source' }
    elseif ($incidentText -match '(provider|model|api endpoint|responses api|llm)') { $boundary = 'provider-api' }
    elseif ($incidentText -match '(network|transport|tls|ssl|proxy|dns|github|\u7f51\u7edc|\u8fde\u63a5|\u4f20\u8f93)') { $boundary = 'network-transport' }
    elseif ($incidentText -match '(jsonl?|ya?ml|markdown|durable|persist|artifact|state|\u8d26\u672c|\u6301\u4e45)') { $boundary = 'durable-data' }
    elseif ($incidentText -match '(path|directory|folder|filesystem|file |\u8def\u5f84|\u76ee\u5f55|\u6587\u4ef6\u7cfb\u7edf)') { $boundary = 'filesystem' }
    elseif ($incidentText -match '(git|commit|branch|merge|rebase|tag|release|\u7248\u672c\u5e93|\u63d0\u4ea4|\u5206\u652f|\u53d1\u5e03)') { $boundary = 'git-repository' }
    elseif ($incidentText -match '(console|display|render|terminal|stdout|stderr|ui|sidebar|\u754c\u9762|\u6e32\u67d3|\u7ec8\u7aef)') { $boundary = 'ui-host' }
    elseif ($incidentText -match '(argument|parameter|shell boundary|cross process|subprocess|\u53c2\u6570|\u8fdb\u7a0b)') { $boundary = 'process-input' }
    elseif ($incidentText -match '(validation|validator|gate|preflight|\u6821\u9a8c|\u95e8\u7981)') { $boundary = 'validation' }
    elseif ($incidentText -match '(agent|owner|route|capability|skill|workflow|\u5b50agent|\u529f\u80fd\u5143)') { $boundary = 'agent-lifecycle' }
    elseif ($incidentText -match '(documentation|readme|terminology|\u672f\u8bed|\u6587\u6863)') { $boundary = 'documentation-contract' }

    $rootCauseFamily = 'undetermined-cause'
    $rootCauseKey = "undetermined::$family::$($module.ToLowerInvariant())::$($component.ToLowerInvariant())"
    $rootCauseConfidence = 'low'
    $rootCauseStatus = 'hypothesis'
    if ($causeText -match '(byte order mark|\bbom\b|legacy code page|mojibake|\u4e71\u7801)') {
        $rootCauseFamily = 'encoding-contract-mismatch'
        if ($causeText -match '(source literal|non ascii|parser|legacy code page|mojibake|\u4e71\u7801)') { $rootCauseKey = 'encoding-contract-mismatch::source-decoding' }
        elseif ($causeText -match '(console|terminal|stdout|stderr)') { $rootCauseKey = 'encoding-contract-mismatch::console-io' }
        elseif ($causeText -match '(argument|parameter|process input|shell boundary)') { $rootCauseKey = 'encoding-contract-mismatch::process-boundary' }
        else { $rootCauseKey = 'encoding-contract-mismatch::data-file-bom' }
        $rootCauseConfidence = 'high'
    }
    elseif ($causeText -match '(separator|slash|backslash|canonical path|path normalization|\u8def\u5f84\u5206\u9694|\u8def\u5f84\u89c4\u8303)') { $rootCauseFamily = 'path-normalization-defect'; $rootCauseKey = 'path-normalization-defect'; $rootCauseConfidence = 'medium' }
    elseif ($causeText -match '(missing precondition|preflight|prerequisite|\u524d\u7f6e\u6761\u4ef6|\u9884\u68c0)') { $rootCauseFamily = 'missing-precondition'; $rootCauseKey = "missing-precondition::$boundary"; $rootCauseConfidence = 'medium' }
    elseif ($causeText -match '(stale|not updated|no longer matched|state mismatch|\u9648\u65e7|\u672a\u66f4\u65b0|\u72b6\u6001\u4e0d\u4e00\u81f4)') { $rootCauseFamily = 'stale-or-divergent-state'; $rootCauseKey = "stale-or-divergent-state::$boundary"; $rootCauseConfidence = 'medium' }
    elseif ($causeText -match '(argumentnull|parameter.*reject|argument types|overload|parameter contract|\u53c2\u6570.*\u62d2\u7edd|\u53c2\u6570\u5951\u7ea6)') { $rootCauseFamily = 'parameter-contract-mismatch'; $rootCauseKey = "parameter-contract-mismatch::$boundary"; $rootCauseConfidence = 'medium' }
    elseif ($causeText -match '(dependency|module not found|command not found|interpreter|\u7f3a\u5c11\u4f9d\u8d56|\u4f9d\u8d56\u4e0d\u53ef\u7528)') { $rootCauseFamily = 'dependency-unavailable'; $rootCauseKey = "dependency-unavailable::$component"; $rootCauseConfidence = 'medium' }
    elseif ($family -eq 'transport-network') { $rootCauseFamily = 'transport-connectivity-failure'; $rootCauseKey = "transport-connectivity-failure::$boundary"; $rootCauseConfidence = 'medium' }
    elseif ($family -eq 'timeout-stall') { $rootCauseFamily = 'timeout-or-progress-failure'; $rootCauseKey = "timeout-or-progress-failure::$module::$component"; $rootCauseConfidence = 'low' }
    elseif ($family -eq 'concurrency-lock') { $rootCauseFamily = 'concurrency-or-lock-contention'; $rootCauseKey = "concurrency-or-lock-contention::$boundary"; $rootCauseConfidence = 'medium' }
    elseif ($causeText -match '(schema mismatch|missing field|field.*missing|\u5b57\u6bb5\u7f3a\u5c11|\u6a21\u5f0f\u4e0d\u5339\u914d)') { $rootCauseFamily = 'schema-contract-mismatch'; $rootCauseKey = "schema-contract-mismatch::$boundary"; $rootCauseConfidence = 'medium' }
    elseif ($causeText -match '(manual.*hash|transcrib|\u624b\u5de5.*\u54c8\u5e0c|\u4eba\u5de5\u6284\u5f55)') { $rootCauseFamily = 'manual-transcription-error'; $rootCauseKey = 'manual-transcription-error'; $rootCauseConfidence = 'high' }
    elseif ($causeText -match '(wrong owner|routing|route.*wrong|owner.*scope|\u4f5c\u7528\u57df|\u8def\u7531\u9519\u8bef)') { $rootCauseFamily = 'ownership-or-scope-mismatch'; $rootCauseKey = "ownership-or-scope-mismatch::$module"; $rootCauseConfidence = 'medium' }
    elseif (Test-ErrorFeedbackUsefulCause $cause) {
        $causeNormalized = ConvertTo-ErrorFeedbackNormalizedText $cause
        $rootCauseFamily = 'reported-specific-cause'
        $rootCauseKey = "reported-specific-cause::$(Get-ErrorFeedbackHash -Value $causeNormalized -Length 12)"
        $rootCauseConfidence = if ($causeNormalized -match '(verified|confirmed|root cause|\u5df2\u9a8c\u8bc1|\u5df2\u786e\u8ba4|\u6839\u56e0)') { 'high' } else { 'medium' }
        if ($rootCauseConfidence -eq 'high') { $rootCauseStatus = 'confirmed' }
    }

    $remediation = 'targeted-code-fix'
    if ($all -match '(utf ?8|\bbom\b|encoding|code page|\u7f16\u7801|\u4e71\u7801)') { $remediation = 'source-encoding-normalization' }
    elseif ($all -match '(path normalization|canonical path|separator|slash|\u8def\u5f84\u89c4\u8303|\u8def\u5f84\u5206\u9694)') { $remediation = 'path-canonicalization' }
    elseif ($all -match '(preflight|prerequisite|validation gate|\u524d\u7f6e|\u9884\u68c0|\u95e8\u7981)') { $remediation = 'preflight-validation' }
    elseif ($all -match '(retry|resume|restart|recovery|\u91cd\u8bd5|\u6062\u590d|\u91cd\u542f)') { $remediation = 'retry-or-resume-recovery' }
    elseif ($all -match '(timeout|budget|heartbeat|\u8d85\u65f6|\u9884\u7b97)') { $remediation = 'timeout-and-progress-control' }
    elseif ($all -match '(reconcile|state|checkpoint|save point|\u72b6\u6001|\u68c0\u67e5\u70b9)') { $remediation = 'state-reconciliation' }
    elseif ($all -match '(parse|schema|serialize|json|\u89e3\u6790|\u6a21\u5f0f|\u5e8f\u5217\u5316)') { $remediation = 'parser-or-schema-repair' }
    elseif ($all -match '(dependency|install|runtime|interpreter|\u4f9d\u8d56|\u5b89\u88c5|\u8fd0\u884c\u65f6)') { $remediation = 'dependency-provisioning' }
    elseif ($all -match '(proxy|dns|network|tls|\u8fde\u63a5|\u7f51\u7edc|\u4ee3\u7406)') { $remediation = 'transport-routing-repair' }
    elseif ($all -match '(rollback|restore|revert|\u56de\u6eda|\u590d\u539f|\u6062\u590d\u65e7)') { $remediation = 'rollback-or-restoration' }
    elseif ($all -match '(documentation|readme|terminology|rename|\u6587\u6863|\u672f\u8bed|\u91cd\u547d\u540d)') { $remediation = 'documentation-or-contract-alignment' }
    elseif ($all -match '(lock|race|concurren|\u9501|\u7ade\u6001|\u5e76\u53d1)') { $remediation = 'concurrency-and-lock-repair' }
    elseif ($all -match '(redact|privacy|secret|credential|\u8131\u654f|\u9690\u79c1|\u51ed\u636e)') { $remediation = 'privacy-and-secret-filtering' }
    elseif ($all -match '(version|tag|release|\u7248\u672c|\u53d1\u5e03)') { $remediation = 'version-or-publication-repair' }
    elseif ($all -match '(telemetry|usage|ledger|resource|\u9065\u6d4b|\u7528\u91cf|\u8d26\u672c|\u8d44\u6e90)') { $remediation = 'telemetry-ingestion-repair' }
    elseif ($all -match '(normalize|sanitiz|canonical|\u89c4\u8303\u5316|\u6e05\u6d17)') { $remediation = 'input-normalization' }

    $sources = New-Object System.Collections.Generic.List[object]
    if ($codeLocation) { $sources.Add([pscustomobject][ordered]@{ source_type='code-location'; value=$codeLocation; confidence='high'; evidence='explicit report code_location'; status='candidate' }) }
    if ($component -and $component -ne 'unspecified') { $sources.Add([pscustomobject][ordered]@{ source_type='component'; value=$component; confidence='medium'; evidence='reported owning component'; status='candidate' }) }
    if ($boundary -ne 'general-runtime') { $sources.Add([pscustomobject][ordered]@{ source_type='runtime-boundary'; value=$boundary; confidence='medium'; evidence='classified from report evidence'; status='candidate' }) }
    if ($module) { $sources.Add([pscustomobject][ordered]@{ source_type='owner-module'; value=$module; confidence='low'; evidence='routing context, not proof of cause'; status='candidate' }) }

    $incidentFingerprint = "$family::$boundary"
    $rootCluster = "CAUSE-$(Get-ErrorFeedbackHash -Value $rootCauseKey -Length 10)"
    $symptomCluster = "SYM-$(Get-ErrorFeedbackHash -Value $incidentFingerprint -Length 10)"
    $remediationCluster = "FIX-$(Get-ErrorFeedbackHash -Value $remediation -Length 10)"
    $sourceKey = "$module::$component::$boundary".ToLowerInvariant()
    $sourceCluster = "SRC-$(Get-ErrorFeedbackHash -Value $sourceKey -Length 10)"
    $incidentConcept = Get-ErrorFeedbackVocabularyConcept -PreferredLabel $family
    $causeConcept = Get-ErrorFeedbackVocabularyConcept -PreferredLabel $rootCauseFamily
    $remediationConcept = Get-ErrorFeedbackVocabularyConcept -PreferredLabel $remediation

    return [pscustomobject][ordered]@{
        incident_family = $family
        incident_type_id = [string]$incidentConcept.concept_id
        incident_preferred_label = [string]$incidentConcept.preferred_label
        incident_family_confidence = $familyConfidence
        incident_boundary = $boundary
        incident_fingerprint = $incidentFingerprint
        root_cause_family = $rootCauseFamily
        root_cause_type_id = [string]$causeConcept.concept_id
        root_cause_preferred_label = [string]$causeConcept.preferred_label
        root_cause_signature = $rootCauseKey
        root_cause_confidence = $rootCauseConfidence
        root_cause_status = $rootCauseStatus
        remediation_strategy = $remediation
        remediation_type_id = [string]$remediationConcept.concept_id
        remediation_preferred_label = [string]$remediationConcept.preferred_label
        taxonomy_authority = [pscustomobject][ordered]@{
            vocabulary_id = [string]$script:ErrorFeedbackVocabulary.vocabulary_id
            vocabulary_model = [string]$script:ErrorFeedbackVocabulary.model
            occurrence_identity_is_separate = $true
        }
        error_source_analysis = [pscustomobject][ordered]@{
            analysis_status = if ($sources.Count -gt 0) { 'candidate-sources-recorded' } else { 'insufficient-evidence' }
            candidates = $sources.ToArray()
            rule = 'Candidates identify where to investigate; only verified evidence may mark a source as confirmed.'
        }
        clusters = [pscustomobject][ordered]@{
            causal_cluster_id = $rootCluster
            symptom_cluster_id = $symptomCluster
            remediation_cluster_id = $remediationCluster
            source_cluster_id = $sourceCluster
        }
    }
}

function Get-ErrorFeedbackRelation {
    param(
        [Parameter(Mandatory)][object]$LeftReport,
        [Parameter(Mandatory)][object]$LeftClassification,
        [Parameter(Mandatory)][object]$RightReport,
        [Parameter(Mandatory)][object]$RightClassification
    )
    $relations = New-Object System.Collections.Generic.List[string]
    $reasons = New-Object System.Collections.Generic.List[string]
    $score = 0
    $leftSymptom = ConvertTo-ErrorFeedbackNormalizedText $LeftReport.symptom
    $rightSymptom = ConvertTo-ErrorFeedbackNormalizedText $RightReport.symptom
    $sameSymptom = [bool]($leftSymptom -and $leftSymptom -eq $rightSymptom)
    $sameOwnerComponent = ([string]$LeftReport.module -eq [string]$RightReport.module) -and ([string]$LeftReport.component -eq [string]$RightReport.component)
    $sameRootSignature = ([string]$LeftClassification.root_cause_signature -eq [string]$RightClassification.root_cause_signature) -and ([string]$LeftClassification.root_cause_family -ne 'undetermined-cause')
    $strongRoot = $sameRootSignature -and ([string]$LeftClassification.root_cause_confidence -in @('medium','high')) -and ([string]$RightClassification.root_cause_confidence -in @('medium','high'))

    if (($sameSymptom -and $sameOwnerComponent) -or ($strongRoot -and $sameOwnerComponent)) {
        $relations.Add('same-incident'); $score += 100
        $reasons.Add($(if ($sameSymptom -and $sameOwnerComponent) { 'exact normalized symptom and owner/component' } else { 'strong shared root-cause signature' }))
    }
    if ($sameRootSignature) { $relations.Add('shared-root-cause'); $score += 40; $reasons.Add('same non-generic root-cause signature') }
    elseif ([string]$LeftClassification.root_cause_family -eq [string]$RightClassification.root_cause_family -and [string]$LeftClassification.root_cause_family -ne 'undetermined-cause') { $relations.Add('root-cause-family-similarity'); $score += 15; $reasons.Add('same root-cause family') }
    if ([string]$LeftClassification.incident_fingerprint -eq [string]$RightClassification.incident_fingerprint) { $relations.Add('symptom-similarity'); $score += 12; $reasons.Add('same incident family and runtime boundary') }
    elseif ([string]$LeftClassification.incident_family -eq [string]$RightClassification.incident_family) { $relations.Add('symptom-family-similarity'); $score += 8; $reasons.Add('same incident family') }
    if ([string]$LeftClassification.remediation_strategy -eq [string]$RightClassification.remediation_strategy) { $relations.Add('remediation-similarity'); $score += 10; $reasons.Add('same remediation strategy') }
    if ($sameOwnerComponent) { $relations.Add('context-similarity'); $score += 7; $reasons.Add('same owner module and component') }
    elseif ([string]$LeftReport.module -eq [string]$RightReport.module) { $relations.Add('owner-similarity'); $score += 3; $reasons.Add('same owner module') }

    return [pscustomobject][ordered]@{
        relation_types = @($relations.ToArray() | Select-Object -Unique)
        score = $score
        confidence = if ($relations -contains 'same-incident') { 'high' } elseif ($score -ge 30) { 'medium' } elseif ($score -gt 0) { 'low' } else { 'none' }
        reasons = $reasons.ToArray()
        may_auto_reopen = [bool]($relations -contains 'same-incident')
    }
}

# Keep originals for local comparison. Only Get-ErrorFeedbackEvidence exports a redacted view.
function Read-ErrorFeedbackInventory([string[]]$Roots) {
    $groups = @{}
    $seen = @{}
    $unreadable = 0
    $missing = 0
    $hasher = [Security.Cryptography.SHA256]::Create()
    try {
        foreach ($entry in $Roots) {
            $project = (Resolve-Path -LiteralPath $entry).Path.TrimEnd('\','/')
            $folder = Join-Path $project '.codex/errors'
            if (-not (Test-Path -LiteralPath $folder -PathType Container)) { $missing++; continue }
            $sourceId = Get-ErrorFeedbackHash $project.ToLowerInvariant() 64
            foreach ($file in Get-ChildItem -LiteralPath $folder -Recurse -Filter report.json -File) {
                if ($seen.ContainsKey($file.FullName)) { continue }
                $seen[$file.FullName] = $true
                try {
                    if ($file.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Unresolved link.' }
                    $bytes = [IO.File]::ReadAllBytes($file.FullName)
                    $version = [BitConverter]::ToString($hasher.ComputeHash($bytes)).Replace('-', '').ToLowerInvariant()
                    $report = [Text.UTF8Encoding]::new($false,$true).GetString($bytes).TrimStart([char]0xFEFF) | ConvertFrom-Json
                    if ($report -isnot [pscustomobject] -or -not $report.status) { throw 'Missing report status.' }
                } catch { $unreadable++; continue }
                $sourceRef = Get-ErrorFeedbackHash $file.FullName.ToLowerInvariant() 64
                $id = if ([string]$report.id -match '^ERR-\d{8}-[A-F0-9]{8}$') { ([string]$report.id).ToUpperInvariant() } else { $null }
                $key = if ($id) { $id } else { "unidentified-$sourceRef" }
                if (-not $groups.ContainsKey($key)) { $groups[$key] = [Collections.Generic.List[object]]::new() }
                $groups[$key].Add([pscustomobject]@{
                    id=$id;project=$sourceId;source=$sourceRef;version=$version;metadata=$file.FullName;report=$report
                })
            }
        }
    } finally { $hasher.Dispose() }
    $items = foreach ($key in @($groups.Keys | Sort-Object)) {
        $copies = $groups[$key].ToArray()
        $versions = @($copies.version | Sort-Object -Unique)
        $statuses = @($copies | ForEach-Object { [string]$_.report.status } | Sort-Object -Unique)
        [pscustomobject]@{
            id=$copies[0].id;copies=$copies;versions=$versions.Count;status_conflict=($statuses.Count -gt 1)
            review_required=(-not $copies[0].id -or $versions.Count -gt 1)
        }
    }
    [pscustomobject]@{groups=@($items);files=$seen.Count;unreadable=$unreadable;missing_ledgers=$missing}
}
