// The logo: a horned demon with fel-green eyes, in a 400x400 box. f = flicker 0..1
function demon(f=.5,q=0){const eye=1+.12*f;
return`<defs>
<linearGradient id=hn x1=0 y1=0 x2=0 y2=1><stop stop-color="#f1e8ff"/><stop offset=.45 stop-color="#a58ad8"/><stop offset=1 stop-color="#4b3278"/></linearGradient>
<linearGradient id=fc x1=0 y1=0 x2=0 y2=1><stop stop-color="#9a78e0"/><stop offset=.55 stop-color="#6a45b0"/><stop offset=1 stop-color="#3b2370"/></linearGradient>
<linearGradient id=fd x1=0 y1=0 x2=0 y2=1><stop stop-color="#7a57c4"/><stop offset=1 stop-color="#2a1850"/></linearGradient>
<linearGradient id=ey x1=0 y1=0 x2=0 y2=1><stop stop-color="#eaffd8"/><stop offset=1 stop-color="#6fe64f"/></linearGradient>
<filter id=gl x=-80% y=-80% width=260% height=260%><feGaussianBlur stdDeviation=11 /></filter><filter id=gl2 x=-80% y=-80% width=260% height=260%><feGaussianBlur stdDeviation=34 /></filter></defs>
<ellipse cx=200 cy=250 rx=120 ry=120 fill="#5fe04a" opacity=${.16+.12*f} filter=url(#gl2) /><g transform="translate(200 214) scale(.95) translate(-200 -200)"><g stroke="#170c2b" stroke-width=7 stroke-linejoin=round><g transform="translate(200 145) scale(1.24 1.18) translate(-200 -145)">
<path id=h d="M172 150 C128 150 92 128 84 84 C80 62 86 40 98 22 C98 58 112 84 142 96 C160 103 178 112 188 128 Z" fill=url(#hn) />
<path d="M228 150 C272 150 308 128 316 84 C320 62 314 40 302 22 C302 58 288 84 258 96 C240 103 222 112 212 128 Z" fill=url(#hn) /></g>
<path d="M118 196 L66 168 L88 222 L124 240 Z" fill=url(#fd) /><path d="M282 196 L334 168 L312 222 L276 240 Z" fill=url(#fd) />
<path d="M200 120 L252 132 L288 178 L284 244 L252 306 L222 340 L200 376 L178 340 L148 306 L116 244 L112 178 L148 132 Z" fill=url(#fc) /></g>
<path d="M200 120 L252 132 L288 178 L284 244 L252 306 L222 340 L200 376 Z" fill="#1c0e38" opacity=.28 />
<path d="M200 128 L222 168 L200 236 L178 168 Z" fill="#c3a6ff" opacity=.55 />
<path d="M124 186 L186 214 L190 226 L130 206 Z" fill="#24133f"/><path d="M276 186 L214 214 L210 226 L270 206 Z" fill="#24133f"/>
<g filter=url(#gl) opacity=${.55+.4*f} fill="#6dff45"><path d="M128 206 L186 230 L170 250 L140 242 Z"/><path d="M272 206 L214 230 L230 250 L260 242 Z"/></g>
<g fill=url(#ey) stroke="#1d3a12" stroke-width=3 stroke-linejoin=round><path d="M130 207 L185 231 L168 247 L142 239 Z"/><path d="M270 207 L215 231 L232 247 L258 239 Z"/></g>
<path d="M190 262 L200 252 L210 262 L200 276 Z" fill="#24133f"/>
<path d="M154 288 L176 296 L200 290 L224 296 L246 288 L234 314 L200 322 L166 314 Z" fill="#170b2c"/>
<path d="M164 291 L171 312 L178 296 Z M236 291 L229 312 L222 296 Z M186 294 L191 306 L196 292 Z M214 294 L209 306 L204 292 Z" fill="#f1e8ff"/></g>`}
