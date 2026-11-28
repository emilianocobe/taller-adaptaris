/* Configuración del sitio del taller. La clave es la «publishable» de Supabase: es pública por diseño
   (las tablas están cerradas; solo responden las funciones nube_aportar y nube_totales). Nunca poner acá la
   secret ni la service_role. Para ensayar sin tocar la sala del taller: agregar ?sala=ensayo a la dirección. */
window.TALLER = {
  supabaseUrl: 'https://ksmhhwbylahvuwcqhtzj.supabase.co',
  supabaseKey: 'sb_publishable_YC4X6J7IbQX_ktFC2_0ZIA_KtsOnW7C',
  sala: (new URLSearchParams(location.search).get('sala') === 'ensayo') ? 'ensayo' : 'osdepym-2026-12-02',
  sitio: 'https://emilianocobe.github.io/taller-adaptaris/'
};
