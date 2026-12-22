import type { NextConfig } from 'next';
const preview=process.env.INVENTGLOBAL_STATIC_PREVIEW==='1';
const config: NextConfig = preview?{output:'export',trailingSlash:true,poweredByHeader:false}:{poweredByHeader:false,async headers(){return [{source:'/:path*',headers:[{key:'X-Content-Type-Options',value:'nosniff'},{key:'Referrer-Policy',value:'strict-origin-when-cross-origin'},{key:'X-Frame-Options',value:'DENY'},{key:'Permissions-Policy',value:'camera=(), microphone=(), geolocation=()'}]}]}};
export default config;
