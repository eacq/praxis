[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$RepositoryRoot = 'F:\codex',
    [Parameter(Mandatory)][string]$WorkspacePath,
    [string]$OutputPath = ''
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$workspaceFull = (Resolve-Path -LiteralPath $WorkspacePath).Path
$workspace = Get-Content -LiteralPath $workspaceFull -Raw -Encoding UTF8 | ConvertFrom-Json
if ($workspace.model -ne 'agent-collaboration-workspace') { throw 'Workspace view requires an Agent Collaboration Workspace projection.' }
if (-not $OutputPath) { $OutputPath = [IO.Path]::ChangeExtension($workspaceFull, '.html') }
$outputFull = [IO.Path]::GetFullPath($OutputPath)
$rootFull = [IO.Path]::GetFullPath($root).TrimEnd('\')
if (-not $outputFull.StartsWith($rootFull + '\', [StringComparison]::OrdinalIgnoreCase)) { throw 'Workspace view output must remain inside RepositoryRoot.' }

function ConvertTo-SafeHtml([object]$Value) { return [Net.WebUtility]::HtmlEncode([string]$Value) }
function Badge([string]$Text, [string]$Tone = 'neutral') {
    $safeTone = ConvertTo-SafeHtml $Tone
    $safeText = ConvertTo-SafeHtml $Text
    return ('<span class="badge {0}">{1}</span>' -f $safeTone, $safeText)
}
function Display-Text([object]$Value) {
    $key = [string]$Value
    $labels = @{
        backlog='待整理'; todo='待开始'; in_progress='进行中'; in_review='待复核'; done='已完成'; blocked='受阻'; cancelled='已取消'
        ready='就绪'; attention='需关注'; review='待复核'; completed='已完成'; active='活跃'; available='可用'; degraded='降级'; unavailable='不可用'
        deferred='已延后'; queued='排队中'; dispatched='已派发'; waiting_local_directory='等待本地目录'; running='运行中'; failed='失败'
        low='低'; medium='中'; high='高'; pending='待处理'; accepted='已接纳'; rejected='已拒绝'
        explicit_user_request='用户明确请求'; 'explicit-user-request'='用户明确请求'; unknown='未知'
        root_work_item='根工作项'; 'root-work-item'='根工作项'; child_work_item='子工作项'; 'child-work-item'='子工作项'
        source_kind='来源类型'; version='版本'; schema_version='架构版本'; executable_found='已发现可执行文件'; root_present='根目录存在'; database_present='数据库存在'; plan_only='仅规划'
        turn_started='回合开始'; turn_finished='回合结束'; child_delegated='子 Agent 已委派'; child_completed='子 Agent 已完成'; child_joined='子 Agent 已接纳'; child_cancelled='子 Agent 已取消'
        delegates='委派'; reports_to='汇报给'; collaborates_with='协作'; supervises='监督'; verifies='复核'
    }
    $normalized = $key -replace '-', '_'
    if ($labels.ContainsKey($key)) { return [string]$labels[$key] }
    if ($labels.ContainsKey($normalized)) { return [string]$labels[$normalized] }
    return $key
}
function Status-Badge([object]$Value, [string]$Tone = '') {
    $raw = [string]$Value
    if (-not $Tone) { $Tone = $raw }
    return Badge (Display-Text $raw) $Tone
}
function Display-Status([object]$Item) {
    if ($Item.PSObject.Properties.Name -contains 'workflow_status' -and $Item.workflow_status) { return [string]$Item.workflow_status }
    switch ([string]$Item.status) {
        'ready' { return 'todo' }
        'attention' { return 'blocked' }
        'review' { return 'in_review' }
        'completed' { return 'done' }
        default { return [string]$Item.status }
    }
}

$boardColumns = @('backlog','todo','in_progress','in_review','done','blocked','cancelled')
$columnLabels = @{backlog='待整理';todo='待开始';in_progress='进行中';in_review='待复核';done='已完成';blocked='受阻';cancelled='已取消'}
$boardHtml = foreach ($column in $boardColumns) {
    $items = @($workspace.work_items | Where-Object { (Display-Status $_) -eq $column })
    $cards = if ($items.Count -eq 0) {
        '<div class="empty">暂无工作项</div>'
    } else {
        @($items | ForEach-Object {
            $safeId = ConvertTo-SafeHtml $_.id
            $safeTitle = ConvertTo-SafeHtml $_.title
            $safeAgent = ConvertTo-SafeHtml $_.agent_id
            $safeUpdated = ConvertTo-SafeHtml $_.updated_at
            $safeStatus = ConvertTo-SafeHtml (Display-Status $_)
            $safeKind = ConvertTo-SafeHtml $_.kind
            $triggerType = if ($_.PSObject.Properties.Name -contains 'trigger') { [string]$_.trigger.type } else { 'unknown' }
            $safeTriggerType = ConvertTo-SafeHtml $triggerType
            $triggerLabel = ConvertTo-SafeHtml (Display-Text $triggerType)
            $mergeBadge = Status-Badge ([string]$_.merge_status) 'muted'
            '<article class="work-card" tabindex="0" data-work-id="{0}" data-title="{2}" data-agent="{4}" data-status="{6}" data-kind="{7}" data-trigger="{8}" title="{0}"><div class="card-kicker"><span class="card-id" style="display:none">{0}</span><span>{1}</span></div><h3>{2}</h3><p>{3}</p><div class="card-footer"><span class="avatar">A</span><span>{4}</span><time>{5}</time></div></article>' -f $safeId, $mergeBadge, $safeTitle, $triggerLabel, $safeAgent, $safeUpdated, $safeStatus, $safeKind, $safeTriggerType
        }) -join [Environment]::NewLine
    }
    $safeColumn = ConvertTo-SafeHtml $column
    $safeLabel = ConvertTo-SafeHtml $columnLabels[$column]
    '<section class="board-column {0}"><header><div><span class="status-dot"></span><strong>{1}</strong><span class="column-count">{2}</span></div><span class="column-menu">...</span></header>{3}</section>' -f $safeColumn, $safeLabel, $items.Count, $cards
}

$attentionHtml = if (@($workspace.attention_items).Count -eq 0) {
    '<div class="empty roomy">当前没有待处理提醒。</div>'
} else {
    @($workspace.attention_items | ForEach-Object {
        $safeSeverity = ConvertTo-SafeHtml $_.severity
        $safeKind = ConvertTo-SafeHtml $_.kind
        $safeSummary = ConvertTo-SafeHtml $_.summary
        '<article class="attention-row {0}">{1}<div><strong>{2}</strong><p>{3}</p></div></article>' -f $safeSeverity, (Status-Badge ([string]$_.severity) ([string]$_.severity)), (ConvertTo-SafeHtml (Display-Text $_.kind)), $safeSummary
    }) -join [Environment]::NewLine
}

$runtimeHtml = @($workspace.runtime_sources.sources | ForEach-Object {
    $details = New-Object System.Collections.Generic.List[string]
    foreach ($name in @('source_kind','version','schema_version','executable_found','root_present','database_present','plan_only')) {
        if ($_.PSObject.Properties.Name -contains $name -and $null -ne $_.$name) { [void]$details.Add(('{0}: {1}' -f (Display-Text $name), (Display-Text $_.$name))) }
    }
    '<article class="runtime-row"><div><span class="avatar runtime">R</span><strong>{0}</strong>{1}</div><p>{2}</p><small>{3}</small></article>' -f (ConvertTo-SafeHtml $_.id), (Status-Badge ([string]$_.status) ([string]$_.status)), (ConvertTo-SafeHtml ($details -join ' / ')), (ConvertTo-SafeHtml $_.authority)
}) -join [Environment]::NewLine
if (-not $runtimeHtml) { $runtimeHtml = '<div class="empty roomy">暂无运行来源证据。</div>' }

$timelineHtml = @($workspace.run_events | Select-Object -Last 80 | ForEach-Object {
    $pairs = @($_.data.PSObject.Properties | ForEach-Object { '{0}={1}' -f $_.Name, [string]$_.Value })
    '<li><span class="event-mark"></span><time>{0}</time><strong>{1}</strong><span>{2}</span></li>' -f (ConvertTo-SafeHtml $_.timestamp), (ConvertTo-SafeHtml (Display-Text $_.type)), (ConvertTo-SafeHtml ($pairs -join ' / '))
}) -join [Environment]::NewLine
if (-not $timelineHtml) { $timelineHtml = '<li class="empty roomy">暂无追加式运行事件。</li>' }

$relationHtml = @($workspace.team.relations | ForEach-Object {
    '<li><strong>{0}</strong><span>{1} &rarr; {2}</span></li>' -f (ConvertTo-SafeHtml (Display-Text $_.type)), (ConvertTo-SafeHtml $_.from), (ConvertTo-SafeHtml $_.to)
}) -join [Environment]::NewLine
if (-not $relationHtml) { $relationHtml = '<li class="empty roomy">暂无 Agent 关系。</li>' }

$attemptHtml = @($workspace.attempts | Sort-Object turn -Descending | ForEach-Object {
    $executionState = if ($_.PSObject.Properties.Name -contains 'execution_state') { [string]$_.execution_state } else { [string]$_.status }
    '<li><div><span class="avatar attempt">{0}</span><strong>{1}</strong></div><span>{2}</span>{3}</li>' -f (ConvertTo-SafeHtml $_.turn), (ConvertTo-SafeHtml $_.operation), (ConvertTo-SafeHtml $_.finished_at), (Status-Badge $executionState $executionState)
}) -join [Environment]::NewLine
if (-not $attemptHtml) { $attemptHtml = '<li class="empty roomy">暂无执行尝试。</li>' }

$rootItem = @($workspace.work_items | Where-Object kind -eq 'root-work-item' | Select-Object -First 1)[0]
$rootTitle = ConvertTo-SafeHtml $rootItem.title
$rootStatus = Display-Status $rootItem
$rootAgent = ConvertTo-SafeHtml $rootItem.agent_id
$rootId = ConvertTo-SafeHtml $rootItem.id
$criteriaHtml = @($rootItem.acceptance_criteria | ForEach-Object { '<li>{0}</li>' -f (ConvertTo-SafeHtml $_) }) -join [Environment]::NewLine
if (-not $criteriaHtml) { $criteriaHtml = '<li class="muted">暂无验收标准。</li>' }
$resourceStatusBadge = Status-Badge ([string]$workspace.resource_evidence.status) ([string]$workspace.resource_evidence.status)
$resourceSummary = ConvertTo-SafeHtml $workspace.resource_evidence.summary
$workspaceStatusBadge = Status-Badge ([string]$workspace.status) ([string]$workspace.status)
$workItemCount = @($workspace.work_items).Count
$attemptCount = @($workspace.attempts).Count
$attentionCount = @($workspace.attention_items).Count
$selectedMode = ConvertTo-SafeHtml $workspace.team.selected_collaboration_mode
$selectedModeLabel = ConvertTo-SafeHtml (Display-Text $workspace.team.selected_collaboration_mode)
$generatedAt = ConvertTo-SafeHtml $workspace.generated_at
$childCount = ConvertTo-SafeHtml $workspace.team.child_count

$html = @"
<!doctype html>
<html lang="zh-CN">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; img-src data:">
<title>智能体协作工作台</title>
<style>
:root{color-scheme:light;--brand:#2774c9;--bg:#f7f7f5;--surface:#fff;--surface-2:#f3f3f1;--line:#e4e4e0;--line-strong:#d7d7d2;--text:#20201e;--muted:#777771;--accent:#111;--green:#168447;--amber:#b56a08;--red:#c43a3a;--blue:#2774c9;--shadow:0 1px 2px rgba(0,0,0,.04)}
*{box-sizing:border-box;scrollbar-width:thin}html,body{margin:0;min-height:100%;background:var(--bg);color:var(--text);font:13px/1.45 Inter,"Segoe UI",system-ui,sans-serif}body{overflow-x:hidden}a:focus-visible,button:focus-visible,.work-card:focus{outline:2px solid var(--brand);outline-offset:2px}.app{display:grid;grid-template-columns:208px minmax(720px,1fr) 292px;min-height:100vh}.sidebar{position:sticky;top:0;height:100vh;border-right:1px solid var(--line);padding:14px 10px;background:#f4f4f2}.workspace-name{display:flex;align-items:center;gap:9px;padding:8px 9px;font-weight:650}.workspace-mark,.avatar{display:inline-grid;place-items:center;width:24px;height:24px;border-radius:50%;background:#222;color:#fff;font-size:11px}.search{margin:8px 4px 14px;padding:8px 10px;border:1px solid var(--line);border-radius:8px;color:var(--muted);background:var(--surface)}.nav-label{padding:12px 10px 5px;color:var(--muted);font-size:11px;text-transform:uppercase;letter-spacing:.05em}.nav a{display:flex;justify-content:space-between;color:var(--muted);text-decoration:none;padding:8px 10px;border-radius:7px}.nav a.active{background:#e7e7e3;color:var(--text);font-weight:650}.nav a:hover{background:#ecece8}.sidebar-note{position:absolute;left:14px;right:14px;bottom:16px;border-top:1px solid var(--line);padding-top:12px;color:var(--muted);font-size:11px}.main{min-width:0;background:var(--surface)}.topbar{height:52px;display:flex;align-items:center;justify-content:space-between;border-bottom:1px solid var(--line);padding:0 18px}.topbar h1{font-size:14px;margin:0}.toolbar{display:flex;align-items:center;gap:7px}.control{display:inline-flex;align-items:center;gap:6px;border:1px solid var(--line);border-radius:7px;padding:6px 9px;background:var(--surface);color:var(--muted)}.control.primary{color:var(--text);font-weight:600}.overview{display:flex;align-items:center;justify-content:space-between;padding:12px 18px;border-bottom:1px solid var(--line)}.tabs{display:flex;gap:5px}.tab{padding:5px 10px;border-radius:7px;color:var(--muted)}.tab.active{background:#ededeb;color:var(--text)}.metrics{display:flex;gap:14px;color:var(--muted)}.metrics strong{color:var(--text)}.board-wrap{overflow-x:auto;padding:14px;background:#fbfbfa;border-bottom:1px solid var(--line)}.board{display:grid;grid-template-columns:repeat(7,minmax(228px,1fr));gap:10px;min-width:1680px}.board-column{min-height:382px;padding:8px;border-radius:9px;background:#f6f6f4}.board-column.in_progress{background:#fbf6ea}.board-column.in_review{background:#eef7ef}.board-column.done{background:#eef5fa}.board-column.blocked{background:#fbefef}.board-column>header{display:flex;justify-content:space-between;padding:3px 3px 9px;color:#3d3d39}.board-column>header>div{display:flex;align-items:center;gap:7px}.status-dot{width:9px;height:9px;border:1.5px solid #aaa;border-radius:50%}.in_progress .status-dot{border-color:#d88b00;background:#fff6d8}.in_review .status-dot{border-color:#2c9a52;background:#dff3e5}.done .status-dot{border-color:#2774c9;background:#dcecf8}.blocked .status-dot{border-color:#d55353;background:#f9dede}.column-count,.column-menu{color:var(--muted);font-weight:400}.work-card{border:1px solid var(--line);border-radius:9px;background:var(--surface);padding:11px;margin-bottom:9px;box-shadow:var(--shadow);cursor:pointer;outline:none}.work-card:hover,.work-card:focus,.work-card.selected{border-color:#a9a9a2;box-shadow:0 0 0 2px rgba(70,70,65,.08)}.card-kicker,.card-footer{display:flex;align-items:center;justify-content:space-between;color:var(--muted);font-size:11px}.work-card h3{font-size:13px;line-height:1.35;margin:9px 0 5px}.work-card p{margin:0 0 12px;color:var(--muted)}.card-footer{justify-content:flex-start;gap:6px}.card-footer time{margin-left:auto}.card-footer .avatar{width:18px;height:18px;font-size:9px}.empty{border:1px dashed var(--line-strong);border-radius:8px;padding:12px;color:#aaa}.roomy{margin:8px 0}.content-grid{display:grid;grid-template-columns:1fr 1fr;gap:12px;padding:14px}.panel{border:1px solid var(--line);border-radius:10px;background:var(--surface);padding:14px}.panel.wide{grid-column:1/-1}.panel h2{font-size:13px;margin:0 0 12px}.attention-row,.runtime-row{display:flex;gap:9px;border-top:1px solid var(--line);padding:10px 0}.attention-row:first-of-type,.runtime-row:first-of-type{border-top:0}.attention-row p,.runtime-row p,.runtime-row small{margin:2px 0;color:var(--muted)}.runtime-row{display:block}.runtime-row>div{display:flex;align-items:center;gap:7px}.runtime-row .avatar{width:20px;height:20px}.badge{display:inline-flex;padding:2px 7px;border-radius:999px;background:#ececea;color:#676761;font-size:10px;margin-left:5px}.badge.active,.badge.available,.badge.completed,.badge.low{background:#e2f2e7;color:var(--green)}.badge.degraded,.badge.in_review,.badge.medium,.badge.queued{background:#f8edd7;color:var(--amber)}.badge.failed,.badge.unavailable,.badge.cancelled,.badge.high{background:#f7dfdf;color:var(--red)}ul.timeline,ul.relations,ul.attempts{list-style:none;margin:0;padding:0}.timeline li{display:grid;grid-template-columns:10px 180px 170px 1fr;gap:8px;padding:8px 0;border-top:1px solid var(--line);color:var(--muted)}.timeline strong{color:var(--text)}.event-mark{width:7px;height:7px;background:#aaa;border-radius:50%;margin-top:6px}.relations li,.attempts li{display:flex;align-items:center;justify-content:space-between;gap:8px;padding:8px 0;border-top:1px solid var(--line)}.relations span,.attempts span{color:var(--muted)}.inspector{position:sticky;top:0;height:100vh;overflow:auto;border-left:1px solid var(--line);background:#fafaf9}.inspector-head{height:52px;display:flex;align-items:center;justify-content:space-between;border-bottom:1px solid var(--line);padding:0 16px}.inspector-section{padding:15px 16px;border-bottom:1px solid var(--line)}.inspector-section h2{font-size:12px;margin:0 0 11px}.property{display:grid;grid-template-columns:74px 1fr;gap:8px;padding:6px 0}.property>span:first-child{color:var(--muted)}.goal{font-size:15px;line-height:1.4;margin:0 0 7px}.criteria{padding-left:18px;margin:8px 0;color:var(--muted)}.resource{white-space:pre-wrap;word-break:break-word;color:var(--muted);font-size:11px}.muted{color:var(--muted)}
@media(prefers-color-scheme:dark){:root{color-scheme:dark;--brand:#6c9bd1;--bg:#171716;--surface:#1d1d1c;--surface-2:#242422;--line:#32322f;--line-strong:#41413d;--text:#eeeeea;--muted:#9a9a92;--shadow:none}.sidebar{background:#191918}.search,.work-card,.panel,.control{background:#20201f}.nav a.active,.tab.active{background:#30302d}.main,.inspector{background:#1d1d1c}.board-wrap{background:#1b1b1a}.board-column{background:#242422}.board-column.in_progress{background:#2a251b}.board-column.in_review{background:#1d2920}.board-column.done{background:#1d262d}.board-column.blocked{background:#2d2020}.badge{background:#30302d}}
@media(max-width:1100px){.app{grid-template-columns:184px minmax(680px,1fr)}.inspector{display:none}.content-grid{grid-template-columns:1fr}}@media(max-width:760px){.app{display:block}.sidebar{position:relative;height:auto;border-right:0;border-bottom:1px solid var(--line)}.sidebar-note{position:static;margin-top:12px}.nav{display:grid;grid-template-columns:repeat(3,1fr)}.nav-label,.search{display:none}.topbar{position:sticky;top:0;background:var(--surface);z-index:2}.overview{align-items:flex-start;gap:10px}.metrics{flex-wrap:wrap}}
</style>
</head>
<body><div class="app">
<aside class="sidebar"><div class="workspace-name"><span class="workspace-mark">C</span><span>Codex 智能体团队</span></div><div class="search">搜索工作区...</div><div class="nav-label">工作区</div><nav class="nav"><a class="active" href="#board"><span>工作项</span><strong>$workItemCount</strong></a><a href="#attention"><span>收件箱</span><strong>$attentionCount</strong></a><a href="#activity"><span>执行记录</span><strong>$attemptCount</strong></a><a href="#team"><span>Agent 与团队</span><strong>$childCount</strong></a><a href="#runtimes"><span>运行来源</span></a><a href="#resources"><span>资源用量</span></a></nav><div class="nav-label">在 Codex 中操作</div><nav class="nav"><a href="#operate"><span>开始 / 继续</span></a><a href="#operate"><span>委派 / 复核</span></a><a href="#operate"><span>恢复 / 停止</span></a></nav><div class="sidebar-note">当前是只读状态投影。所有操作仍在 Codex 任务中执行，并经过既有 Agent 权限与验收门禁。</div></aside>
<main class="main"><header class="topbar"><h1>智能体协作工作台</h1><div class="toolbar">$workspaceStatusBadge<span class="control">生成于 $generatedAt</span></div></header><section class="overview"><div class="tabs"><span class="tab active">全部</span><span class="tab">Agent</span><span class="tab">执行尝试</span></div><div class="metrics"><span><strong>$workItemCount</strong> 个工作项</span><span><strong>$attemptCount</strong> 次执行尝试</span><span><strong>$attentionCount</strong> 项需关注</span><span class="control primary" title="$selectedMode">$selectedModeLabel</span></div></section>
<section class="board-wrap" id="board"><div class="board">$($boardHtml -join [Environment]::NewLine)</div></section>
<div class="content-grid"><section class="panel" id="attention"><h2>待处理收件箱</h2>$attentionHtml</section><section class="panel" id="runtimes"><h2>运行来源</h2>$runtimeHtml</section><section class="panel" id="team"><h2>团队与关系</h2><ul class="relations">$relationHtml</ul></section><section class="panel" id="resources"><h2>资源证据</h2><p>$resourceStatusBadge</p><div class="resource">$resourceSummary</div></section><section class="panel wide" id="operate"><h2>在 Codex 中操作</h2><p class="muted">在当前任务中调用 <strong>`$agent-collaboration-workspace</strong>，再要求开始、继续、恢复、委派、复核、接纳、取消或刷新。此界面是宿主壳层适配器；Global Experience Agent 仍是唯一控制器。</p></section></div></main>
<aside class="inspector"><div class="inspector-head"><strong>工作项</strong><span id="inspector-status">$(Status-Badge $rootStatus $rootStatus)</span></div><section class="inspector-section"><p class="goal" id="inspector-title">$rootTitle</p><div class="muted" id="inspector-id">$rootId</div></section><section class="inspector-section"><h2>属性</h2><div class="property"><span>类型</span><span id="inspector-kind" data-machine-value="root-work-item">根工作项</span></div><div class="property"><span>负责人</span><span id="inspector-agent">$rootAgent</span></div><div class="property"><span>触发方式</span><span id="inspector-trigger" data-machine-value="explicit-user-request">用户明确请求</span></div><div class="property"><span>协作模式</span><span title="$selectedMode">$selectedModeLabel</span></div><div class="property"><span>子 Agent</span><span>$childCount</span></div></section><section class="inspector-section"><h2>验收标准</h2><ul class="criteria">$criteriaHtml</ul></section><section class="inspector-section"><h2>执行尝试</h2><ul class="attempts">$attemptHtml</ul></section><section class="inspector-section"><h2>完成约束</h2><p class="muted">一次执行尝试完成，不等于整个工作项完成。只有验收证据通过并完成责任复核后，工作项才能进入“已完成”。</p></section></aside>
</div><script>
(function(){
  var cards=Array.prototype.slice.call(document.querySelectorAll('.work-card'));
  var title=document.getElementById('inspector-title');
  var id=document.getElementById('inspector-id');
  var agent=document.getElementById('inspector-agent');
  var status=document.getElementById('inspector-status');
  var kind=document.getElementById('inspector-kind');
  var trigger=document.getElementById('inspector-trigger');
  var labels={
    backlog:'待整理','todo':'待开始',in_progress:'进行中',in_review:'待复核',done:'已完成',blocked:'受阻',cancelled:'已取消',
    ready:'就绪',attention:'需关注',review:'待复核',completed:'已完成',running:'运行中',failed:'失败',unknown:'未知',
    'root-work-item':'根工作项','child-work-item':'子工作项','explicit-user-request':'用户明确请求'
  };
  function label(value){return labels[value]||labels[String(value).replace(/-/g,'_')]||value||'';}
  function selectCard(card){
    cards.forEach(function(item){item.classList.remove('selected');});
    card.classList.add('selected');
    title.textContent=card.getAttribute('data-title')||'';
    id.textContent=card.getAttribute('data-work-id')||'';
    agent.textContent=card.getAttribute('data-agent')||'';
    var kindValue=card.getAttribute('data-kind')||'';
    var triggerValue=card.getAttribute('data-trigger')||'';
    var statusValue=card.getAttribute('data-status')||'unknown';
    kind.setAttribute('data-machine-value',kindValue);kind.textContent=label(kindValue);
    trigger.setAttribute('data-machine-value',triggerValue);trigger.textContent=label(triggerValue);
    status.setAttribute('data-machine-value',statusValue);status.textContent=label(statusValue);
    window.location.hash='work/'+encodeURIComponent(card.getAttribute('data-work-id')||'');
  }
  cards.forEach(function(card){
    card.addEventListener('click',function(){selectCard(card);});
    card.addEventListener('keydown',function(event){if(event.key==='Enter'||event.key===' '){event.preventDefault();selectCard(card);}});
  });
})();
</script></body></html>
"@

$parent = Split-Path -Parent $outputFull
if (-not (Test-Path -LiteralPath $parent -PathType Container)) { New-Item -ItemType Directory -Force -Path $parent | Out-Null }
[IO.File]::WriteAllText($outputFull, $html, [Text.UTF8Encoding]::new($false))
[pscustomobject][ordered]@{
    status = 'rendered'
    model = 'agent-collaboration-workspace-view'
    visual_contract = 'codex-shell-with-multica-workflow-hierarchy'
    output = ($outputFull.Substring($root.Length).TrimStart('\') -replace '\\','/')
    mutation_endpoints = $false
    source = ($workspaceFull.Substring($root.Length).TrimStart('\') -replace '\\','/')
} | ConvertTo-Json -Depth 4
