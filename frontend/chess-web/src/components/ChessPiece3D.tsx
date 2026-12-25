interface ChessPiece3DProps {
  color: 'w' | 'b';
  type: 'p' | 'n' | 'b' | 'r' | 'q' | 'k';
}

export function ChessPiece3D({ color, type }: ChessPiece3DProps) {
  const isWhite = color === 'w';
  const gradId = `piece-grad-${color}-${type}`;
  const baseGradId = `base-grad-${color}-${type}`;
  const stroke = isWhite ? '#8C7B5B' : '#4B5563';

  return (
    <svg
      viewBox="0 0 64 64"
      className="h-[88%] w-[88%] select-none drop-shadow-[0_4px_4px_rgba(0,0,0,0.45)] transition-transform duration-150 group-hover:-translate-y-1 group-hover:scale-110"
      aria-hidden="true"
    >
      <defs>
        <linearGradient id={gradId} x1="20%" y1="0%" x2="80%" y2="100%">
          {isWhite ? (
            <>
              <stop offset="0%" stopColor="#FFFFFF" />
              <stop offset="45%" stopColor="#F4ECD8" />
              <stop offset="100%" stopColor="#C9B996" />
            </>
          ) : (
            <>
              <stop offset="0%" stopColor="#5C6370" />
              <stop offset="35%" stopColor="#262930" />
              <stop offset="100%" stopColor="#0D0E12" />
            </>
          )}
        </linearGradient>
        <linearGradient id={baseGradId} x1="0%" y1="0%" x2="100%" y2="0%">
          {isWhite ? (
            <>
              <stop offset="0%" stopColor="#C7B693" />
              <stop offset="50%" stopColor="#FFFDF5" />
              <stop offset="100%" stopColor="#B8A57E" />
            </>
          ) : (
            <>
              <stop offset="0%" stopColor="#121418" />
              <stop offset="50%" stopColor="#4F5663" />
              <stop offset="100%" stopColor="#0B0C0F" />
            </>
          )}
        </linearGradient>
      </defs>

      {/* Soft ground shadow */}
      <ellipse cx="32" cy="57" rx="18" ry="4.2" fill="rgba(0,0,0,0.38)" />

      {/* 3D Pedestal base */}
      <ellipse cx="32" cy="53" rx="15.5" ry="4.5" fill={`url(#${baseGradId})`} stroke={stroke} strokeWidth="1" />

      {type === 'p' && (
        <g stroke={stroke} strokeWidth="1.2" strokeLinejoin="round">
          <path d="M22 52 C23 41, 27 36, 28 29 H36 C37 36, 41 41, 42 52 Z" fill={`url(#${gradId})`} />
          <ellipse cx="32" cy="29" rx="6.5" ry="2.2" fill={`url(#${baseGradId})`} />
          <circle cx="32" cy="20" r="7.5" fill={`url(#${gradId})`} />
          <ellipse cx="29.5" cy="17.5" rx="2.2" ry="1.4" fill="rgba(255,255,255,0.45)" stroke="none" />
        </g>
      )}

      {type === 'r' && (
        <g stroke={stroke} strokeWidth="1.2" strokeLinejoin="round">
          <path d="M20 52 L23 26 H41 L44 52 Z" fill={`url(#${gradId})`} />
          <rect x="19" y="14" width="26" height="12" rx="1.5" fill={`url(#${gradId})`} />
          <rect x="19" y="11" width="5.5" height="5" fill={`url(#${gradId})`} />
          <rect x="29.25" y="11" width="5.5" height="5" fill={`url(#${gradId})`} />
          <rect x="39.5" y="11" width="5.5" height="5" fill={`url(#${gradId})`} />
          <ellipse cx="32" cy="26" rx="9.5" ry="2.2" fill={`url(#${baseGradId})`} />
        </g>
      )}

      {type === 'n' && (
        <g stroke={stroke} strokeWidth="1.2" strokeLinejoin="round">
          <path
            d="M21 52 C21 44, 24 38, 25 32 C20 31, 18 27, 21 23 L29 14 L32 10 L35 15 C41 19, 44 27, 42 36 C41 42, 43 47, 43 52 Z"
            fill={`url(#${gradId})`}
          />
          <circle cx="28.5" cy="21" r="1.4" fill={isWhite ? '#4A3F2B' : '#E5E7EB'} stroke="none" />
          <path d="M33 17 C36 22, 37 28, 35 35" fill="none" stroke={isWhite ? '#B8A57E' : '#6B7280'} strokeWidth="1.3" />
        </g>
      )}

      {type === 'b' && (
        <g stroke={stroke} strokeWidth="1.2" strokeLinejoin="round">
          <path d="M21 52 C23 41, 27 36, 28 31 H36 C37 36, 41 41, 43 52 Z" fill={`url(#${gradId})`} />
          <ellipse cx="32" cy="31" rx="7" ry="2.2" fill={`url(#${baseGradId})`} />
          <path d="M32 12 C23 18, 23 27, 28 31 H36 C41 27, 41 18, 32 12 Z" fill={`url(#${gradId})`} />
          <circle cx="32" cy="10.5" r="2.6" fill={`url(#${gradId})`} />
          <line x1="29" y1="20" x2="35" y2="26" stroke={isWhite ? '#8C7B5B' : '#9CA3AF'} strokeWidth="1.4" />
        </g>
      )}

      {type === 'q' && (
        <g stroke={stroke} strokeWidth="1.2" strokeLinejoin="round">
          <path d="M19 52 C21 40, 26 35, 27 29 H37 C38 35, 43 40, 45 52 Z" fill={`url(#${gradId})`} />
          <path d="M18 18 L24 29 H40 L46 18 L39 24 L32 13 L25 24 Z" fill={`url(#${gradId})`} />
          <circle cx="17.5" cy="16.5" r="2.5" fill={`url(#${gradId})`} />
          <circle cx="32" cy="11.5" r="2.8" fill={`url(#${gradId})`} />
          <circle cx="46.5" cy="16.5" r="2.5" fill={`url(#${gradId})`} />
          <ellipse cx="32" cy="29.5" rx="8.5" ry="2.2" fill={`url(#${baseGradId})`} />
        </g>
      )}

      {type === 'k' && (
        <g stroke={stroke} strokeWidth="1.2" strokeLinejoin="round">
          <path d="M19 52 C21 40, 26 35, 27 28 H37 C38 35, 43 40, 45 52 Z" fill={`url(#${gradId})`} />
          <path d="M21 28 C18 20, 23 14, 32 19 C41 14, 46 20, 43 28 Z" fill={`url(#${gradId})`} />
          <ellipse cx="32" cy="28.5" rx="9" ry="2.4" fill={`url(#${baseGradId})`} />
          <path d="M32 7 V17 M27 11.5 H37" stroke={isWhite ? '#7A6848' : '#E5E7EB'} strokeWidth="2.8" strokeLinecap="round" />
        </g>
      )}
    </svg>
  );
}
