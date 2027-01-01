import { escapeHtml } from './csp'

const SCOPE_LABELS: Record<string, string> = {
	'not:read': 'Read your projects, tasks, and notes',
	'not:write': 'Create and edit projects, tasks, and notes',
	openid: 'Identify your account',
	profile: 'View your profile name and photo',
	offline_access: 'Keep this connection active',
}

function baseStyles(): string {
	return `:root{--bg:#f4f7fa;--surface:#ffffff;--ink:#0f172a;--muted:#475569;--border:#dbe3ee;--accent:#3b5998;--accent-hover:#2f477a;--danger:#b42318;--danger-bg:#fef3f2}*{box-sizing:border-box}body{margin:0;min-height:100vh;display:flex;align-items:center;justify-content:center;padding:24px;background:var(--bg);color:var(--ink);font-family:system-ui,-apple-system,"Segoe UI",sans-serif}.card{width:100%;max-width:420px;background:var(--surface);border:1px solid var(--border);border-radius:16px;padding:28px;box-shadow:0 8px 24px rgba(15,23,42,.06)}.brand{display:flex;align-items:center;gap:10px;margin-bottom:20px;font-weight:700;font-size:18px}.logo{width:32px;height:32px;border-radius:8px;background:var(--accent);color:#fff;display:inline-flex;align-items:center;justify-content:center;font-weight:800}h1{margin:0 0 8px;font-size:22px;line-height:1.25}p{margin:0 0 16px;color:var(--muted);font-size:14px;line-height:1.5}.meta{background:var(--bg);border:1px solid var(--border);border-radius:10px;padding:12px 14px;margin-bottom:16px;font-size:13px;color:var(--muted);word-break:break-word}.meta strong{color:var(--ink)}.scopes{list-style:none;padding:0;margin:0 0 20px;display:flex;flex-direction:column;gap:10px}.scopes li{padding:10px 12px;border:1px solid var(--border);border-radius:10px;font-size:14px;color:var(--ink)}.actions{display:flex;gap:10px}.btn{flex:1;appearance:none;border:1px solid var(--border);border-radius:10px;padding:12px 16px;font-size:14px;font-weight:600;cursor:pointer;background:var(--surface);color:var(--ink)}.btn-primary{background:var(--accent);border-color:var(--accent);color:#fff}.btn-primary:hover{background:var(--accent-hover)}.btn-danger{color:var(--danger);border-color:#fecdca;background:var(--danger-bg)}.btn-full{width:100%}.error-text{margin-top:12px;color:var(--danger);font-size:13px;min-height:18px}`
}

function layout(params: { nonce: string; title: string; body: string; script?: string }): string {
	const scriptTag = params.script
		? `<script nonce="${escapeHtml(params.nonce)}">${params.script}</script>`
		: ''
	return `<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>${escapeHtml(params.title)}</title><style nonce="${escapeHtml(params.nonce)}">${baseStyles()}</style></head><body><main class="card"><div class="brand"><span class="logo">N</span><span>Not</span></div>${params.body}</main>${scriptTag}</body></html>`
}

export function renderSignInPage(params: { nonce: string; oauthQuery: string }): string {
	const escapedQuery = escapeHtml(params.oauthQuery)
	const body = `<h1>Sign in to Not</h1><p>Sign in with Google to continue connecting your assistant.</p><button type="button" id="google-sign-in" class="btn btn-primary btn-full" data-oauth-query="${escapedQuery}">Continue with Google</button><div id="error" class="error-text" role="alert"></div>`
	const script = `const signInButton=document.getElementById('google-sign-in');const errorElement=document.getElementById('error');signInButton.addEventListener('click',async()=>{signInButton.disabled=true;errorElement.textContent='';try{const oauthQuery=signInButton.dataset.oauthQuery||'';const callbackUrl=oauthQuery?'/oauth/consent?oauth_query='+encodeURIComponent(oauthQuery):'/';const response=await fetch('/api/auth/sign-in/social',{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify({provider:'google',callbackURL:callbackUrl})});const payload=await response.json().catch(()=>({}));if(response.ok&&typeof payload.url==='string'){window.location.assign(payload.url);return;}errorElement.textContent=payload.message||'Unable to start sign in.';}catch{errorElement.textContent='Unable to reach server.';}signInButton.disabled=false;});`
	return layout({ nonce: params.nonce, title: 'Sign in - Not', body, script })
}

export function renderConsentPage(params: {
	nonce: string
	clientName: string
	redirectHost: string
	scopes: string[]
	oauthQuery: string
}): string {
	const safeClientName = escapeHtml(params.clientName || 'Unknown application')
	const safeRedirectHost = escapeHtml(params.redirectHost || 'unknown host')
	const safeOauthQuery = escapeHtml(params.oauthQuery)
	const scopeItems = params.scopes
		.filter((scope) => scope.length > 0)
		.map((scope) => `<li>${escapeHtml(SCOPE_LABELS[scope] ?? scope)}</li>`)
		.join('')
	const body = `<h1>Authorize ${safeClientName}</h1><p>This application is requesting access to your Not workspace.</p><div class="meta">Redirects back to <strong>${safeRedirectHost}</strong></div><ul class="scopes">${scopeItems}</ul><div class="actions" id="consent-actions" data-oauth-query="${safeOauthQuery}"><button type="button" id="deny-btn" class="btn btn-danger">Deny</button><button type="button" id="allow-btn" class="btn btn-primary">Allow</button></div><div id="error" class="error-text" role="alert"></div>`
	const script = `const container=document.getElementById('consent-actions');const allowButton=document.getElementById('allow-btn');const denyButton=document.getElementById('deny-btn');const errorElement=document.getElementById('error');async function submit(accept){allowButton.disabled=true;denyButton.disabled=true;errorElement.textContent='';try{const response=await fetch('/api/auth/oauth2/consent',{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify({accept,oauth_query:container.dataset.oauthQuery||''})});const payload=await response.json().catch(()=>({}));if(response.ok&&typeof payload.url==='string'){window.location.assign(payload.url);return;}errorElement.textContent=payload.error_description||payload.message||'Unable to complete authorization.';}catch{errorElement.textContent='Unable to reach server.';}allowButton.disabled=false;denyButton.disabled=false;}allowButton.addEventListener('click',()=>submit(true));denyButton.addEventListener('click',()=>submit(false));`
	return layout({ nonce: params.nonce, title: 'Authorize - Not', body, script })
}

export function renderErrorPage(params: { nonce: string; message: string }): string {
	const safeMessage = escapeHtml(params.message)
	const body = `<h1>Authorization error</h1><p>${safeMessage}</p>`
	return layout({ nonce: params.nonce, title: 'Authorization error - Not', body })
}
