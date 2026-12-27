interface ChessPiece3DProps {
  flat?: boolean;
  color: 'w' | 'b';
  type: 'p' | 'n' | 'b' | 'r' | 'q' | 'k';
}

export function ChessPiece3D({ color, type, flat = false }: ChessPiece3DProps) {
  if (!flat) {
    return (
      <img
        src={`${import.meta.env.BASE_URL}pieces/${color}${type}.png`}
        alt=""
        draggable={false}
        className="pointer-events-none h-full w-full select-none object-contain transition-transform duration-150 group-hover:-translate-y-1 group-hover:scale-105"
      />
    );
  }

  const isWhite = color === 'w';
  const idPrefix = `p3d-${color}-${type}`;
  const bodyGrad = `${idPrefix}-body`;
  const baseGrad = `${idPrefix}-base`;
  const rimGrad = `${idPrefix}-rim`;
  const sphereGrad = `${idPrefix}-sphere`;
  const stroke = isWhite ? '#7A6447' : '#08090C';
  const highlight = isWhite ? 'rgba(255,252,242,0.82)' : 'rgba(215,220,230,0.48)';
  const ringStroke = isWhite ? '#A48C68' : '#4E535C';

  return (
    <svg
      viewBox="0 0 64 64"
      className="h-[92%] w-[92%] select-none drop-shadow-[0_6px_5px_rgba(0,0,0,0.55)] transition-transform duration-150 group-hover:-translate-y-1 group-hover:scale-110"
      aria-hidden="true"
    >
      <defs>
        {/* Cylindrical lathe-turned body gradient */}
        <linearGradient id={bodyGrad} x1="0%" y1="0%" x2="100%" y2="0%">
          {isWhite ? (
            <>
              <stop offset="0%" stopColor="#9C8460" />
              <stop offset="22%" stopColor="#F8F0DD" />
              <stop offset="48%" stopColor="#FFFBF0" />
              <stop offset="76%" stopColor="#CBB590" />
              <stop offset="100%" stopColor="#6D583D" />
            </>
          ) : (
            <>
              <stop offset="0%" stopColor="#0E1014" />
              <stop offset="22%" stopColor="#4F545D" />
              <stop offset="46%" stopColor="#6C727D" />
              <stop offset="74%" stopColor="#22252A" />
              <stop offset="100%" stopColor="#07080A" />
            </>
          )}
        </linearGradient>

        {/* Stepped pedestal base gradient */}
        <linearGradient id={baseGrad} x1="0%" y1="0%" x2="100%" y2="0%">
          {isWhite ? (
            <>
              <stop offset="0%" stopColor="#7C6648" />
              <stop offset="28%" stopColor="#EFE3C6" />
              <stop offset="55%" stopColor="#FFFBF0" />
              <stop offset="82%" stopColor="#B89F7A" />
              <stop offset="100%" stopColor="#5C4A33" />
            </>
          ) : (
            <>
              <stop offset="0%" stopColor="#0A0B0E" />
              <stop offset="30%" stopColor="#3E424A" />
              <stop offset="55%" stopColor="#5A606B" />
              <stop offset="80%" stopColor="#1A1D22" />
              <stop offset="100%" stopColor="#050608" />
            </>
          )}
        </linearGradient>

        {/* Subtle top rim highlight gradient */}
        <linearGradient id={rimGrad} x1="0%" y1="0%" x2="0%" y2="100%">
          {isWhite ? (
            <>
              <stop offset="0%" stopColor="#FFFDF7" />
              <stop offset="100%" stopColor="#B99F78" />
            </>
          ) : (
            <>
              <stop offset="0%" stopColor="#6A707C" />
              <stop offset="100%" stopColor="#14161A" />
            </>
          )}
        </linearGradient>

        {/* Glossy radial specular gradient for rounded tops */}
        <radialGradient id={sphereGrad} cx="36%" cy="28%" r="68%">
          {isWhite ? (
            <>
              <stop offset="0%" stopColor="#FFFFFF" />
              <stop offset="38%" stopColor="#F5EAD0" />
              <stop offset="78%" stopColor="#C1AA83" />
              <stop offset="100%" stopColor="#745E41" />
            </>
          ) : (
            <>
              <stop offset="0%" stopColor="#858C99" />
              <stop offset="32%" stopColor="#3A3E46" />
              <stop offset="72%" stopColor="#15181D" />
              <stop offset="100%" stopColor="#060709" />
            </>
          )}
        </radialGradient>
      </defs>

      {/* Soft contact shadow on wooden square */}
      <ellipse cx="33" cy="57.5" rx="20" ry="5" fill="rgba(0,0,0,0.48)" />

      {/* Thick lathe-turned two-tier pedestal base */}
      <ellipse cx="32" cy="54.2" rx="18" ry="5" fill={`url(#${baseGrad})`} stroke={stroke} strokeWidth="0.9" />
      <ellipse cx="32" cy="51.2" rx="15.2" ry="3.8" fill={`url(#${rimGrad})`} stroke={ringStroke} strokeWidth="0.7" />

      {type === 'p' && (
        <g stroke={stroke} strokeWidth="0.9" strokeLinejoin="round">
          <path d="M21 51 C23 41, 26.5 36, 27.2 29.5 H36.8 C37.5 36, 41 41, 43 51 Z" fill={`url(#${bodyGrad})`} />
          {/* Turned collar rings */}
          <ellipse cx="32" cy="30.5" rx="8.5" ry="2.4" fill={`url(#${baseGrad})`} />
          <ellipse cx="32" cy="28.2" rx="7.2" ry="2" fill={`url(#${rimGrad})`} />
          {/* Glossy sphere head */}
          <circle cx="32" cy="19.5" r="9" fill={`url(#${sphereGrad})`} />
          <ellipse cx="28.8" cy="15.8" rx="3" ry="1.8" transform="rotate(-24 28.8 15.8)" fill={highlight} stroke="none" />
        </g>
      )}

      {type === 'r' && (
        <g stroke={stroke} strokeWidth="0.9" strokeLinejoin="round">
          {/* Tapered tower shaft */}
          <path d="M19.5 51 L22.5 27 H41.5 L44.5 51 Z" fill={`url(#${bodyGrad})`} />
          {/* Mid collar ring */}
          <ellipse cx="32" cy="27.2" rx="10.8" ry="2.7" fill={`url(#${baseGrad})`} />
          {/* Heavy turret crown */}
          <rect x="18" y="14.5" width="28" height="12.2" rx="2" fill={`url(#${bodyGrad})`} />
          {/* Dark recessed hollow inside turret */}
          <ellipse cx="32" cy="15" rx="11" ry="2.6" fill={isWhite ? '#7A6447' : '#060709'} stroke="none" />
          {/* Crenellations */}
          <rect x="17.8" y="10.5" width="6.2" height="6.2" rx="0.8" fill={`url(#${rimGrad})`} />
          <rect x="28.9" y="10.5" width="6.2" height="6.2" rx="0.8" fill={`url(#${rimGrad})`} />
          <rect x="40" y="10.5" width="6.2" height="6.2" rx="0.8" fill={`url(#${rimGrad})`} />
          {/* Subtle top specular strip */}
          <line x1="21" y1="18.5" x2="21" y2="24" stroke={highlight} strokeWidth="1.4" strokeLinecap="round" opacity="0.55" />
        </g>
      )}

      {type === 'n' && (
        <g stroke={stroke} strokeWidth="0.9" strokeLinejoin="round">
          {/* Stepped neck base */}
          <path d="M20 51 C20.5 43.5, 23 39, 24.5 34 H39.5 C41 39, 43.5 43.5, 44 51 Z" fill={`url(#${bodyGrad})`} />
          {/* Sculpted Staunton horse head & arched mane */}
          <path
            d="M23.5 37 C23 32, 24 27, 25 23 L19.2 26.2 C16.8 25.4, 16.5 22, 18.8 19.8 L27.2 12.2 L30.2 8.2 L33.8 12.5 C40.8 16.5, 44.5 25.5, 42.2 37.5 C41.5 41.5, 42.5 46, 43.5 51 H20.5 C21.5 46, 22.8 41.5, 23.5 37 Z"
            fill={`url(#${bodyGrad})`}
          />
          {/* Carved jaw & cheek highlight */}
          <path d="M27.5 20.5 C25 23.5, 22 25.5, 19.5 24.8" fill="none" stroke={ringStroke} strokeWidth="1.1" />
          {/* Mane ridge lines */}
          <path d="M32.5 14 C36.5 18.5, 38.2 25.5, 36.2 34.5" fill="none" stroke={ringStroke} strokeWidth="1.4" />
          <path d="M35.5 16.5 C39 21, 40.2 27, 38.5 35.5" fill="none" stroke={ringStroke} strokeWidth="1" opacity="0.8" />
          {/* Nostril & eye */}
          <circle cx="20.2" cy="22.4" r="1.1" fill={isWhite ? '#5C4A33' : '#9CA3AF'} stroke="none" />
          <circle cx="27.2" cy="18.2" r="1.3" fill={isWhite ? '#4A3A26' : '#E5E7EB'} stroke="none" />
          {/* Glossy highlight on arched neck */}
          <path d="M28.5 13 C31.5 16, 33 21, 31.8 27" fill="none" stroke={highlight} strokeWidth="1.8" strokeLinecap="round" opacity="0.6" />
        </g>
      )}

      {type === 'b' && (
        <g stroke={stroke} strokeWidth="0.9" strokeLinejoin="round">
          <path d="M20.5 51 C22.5 40.5, 26.2 35.5, 27 30.5 H37 C37.8 35.5, 41.5 40.5, 43.5 51 Z" fill={`url(#${bodyGrad})`} />
          {/* Double collar rings */}
          <ellipse cx="32" cy="31.5" rx="9" ry="2.5" fill={`url(#${baseGrad})`} />
          <ellipse cx="32" cy="29.2" rx="7.6" ry="2" fill={`url(#${rimGrad})`} />
          {/* Mitre dome */}
          <path d="M32 10.5 C21.8 16.5, 22 25.5, 27 29.2 H37 C42 25.5, 42.2 16.5, 32 10.5 Z" fill={`url(#${sphereGrad})`} />
          {/* Mitre slit */}
          <line x1="28.2" y1="18.5" x2="35.8" y2="25" stroke={isWhite ? '#6E583D' : '#9CA3AF'} strokeWidth="1.5" strokeLinecap="round" />
          {/* Top finial button */}
          <circle cx="32" cy="9.2" r="2.8" fill={`url(#${sphereGrad})`} />
          <ellipse cx="28.8" cy="16.5" rx="2.2" ry="1.3" transform="rotate(-32 28.8 16.5)" fill={highlight} stroke="none" />
        </g>
      )}

      {type === 'q' && (
        <g stroke={stroke} strokeWidth="0.9" strokeLinejoin="round">
          <path d="M18.8 51 C21 39.5, 25.5 34.5, 26.5 29 H37.5 C38.5 34.5, 43 39.5, 45.2 51 Z" fill={`url(#${bodyGrad})`} />
          {/* Wide collar */}
          <ellipse cx="32" cy="30.2" rx="10" ry="2.7" fill={`url(#${baseGrad})`} />
          {/* Flared crown points */}
          <path d="M16.5 17.5 L22.8 29 H41.2 L47.5 17.5 L40 23.5 L35.5 13 L32 22.5 L28.5 13 L24 23.5 Z" fill={`url(#${bodyGrad})`} />
          {/* Crown pearls */}
          <circle cx="16.2" cy="16" r="2.4" fill={`url(#${sphereGrad})`} />
          <circle cx="28.2" cy="11.8" r="2.4" fill={`url(#${sphereGrad})`} />
          <circle cx="35.8" cy="11.8" r="2.4" fill={`url(#${sphereGrad})`} />
          <circle cx="47.8" cy="16" r="2.4" fill={`url(#${sphereGrad})`} />
          <circle cx="32" cy="21" r="2.2" fill={`url(#${sphereGrad})`} />
          <ellipse cx="27" cy="34" rx="2.2" ry="6" fill={highlight} opacity="0.4" stroke="none" />
        </g>
      )}

      {type === 'k' && (
        <g stroke={stroke} strokeWidth="0.9" strokeLinejoin="round">
          <path d="M18.8 51 C21 39.5, 25.5 34, 26.5 28 H37.5 C38.5 34, 43 39.5, 45.2 51 Z" fill={`url(#${bodyGrad})`} />
          {/* Double turned collar */}
          <ellipse cx="32" cy="29.5" rx="10.5" ry="2.8" fill={`url(#${baseGrad})`} />
          <ellipse cx="32" cy="27" rx="8.8" ry="2.2" fill={`url(#${rimGrad})`} />
          {/* Flared royal crown */}
          <path d="M20.5 27 C17.5 19.5, 22.5 13.5, 32 17.5 C41.5 13.5, 46.5 19.5, 43.5 27 Z" fill={`url(#${sphereGrad})`} />
          {/* Bold finial cross */}
          <path d="M32 5.5 V15.8 M26.8 10 H37.2" stroke={isWhite ? '#7A6447' : '#D1D5DB'} strokeWidth="3.2" strokeLinecap="round" />
          <path d="M32 5.5 V15.8 M26.8 10 H37.2" stroke={isWhite ? '#FFFBF0' : '#4B5563'} strokeWidth="1.2" strokeLinecap="round" />
          <ellipse cx="27.5" cy="19.5" rx="2.6" ry="1.4" transform="rotate(-18 27.5 19.5)" fill={highlight} stroke="none" />
        </g>
      )}
    </svg>
  );
}
