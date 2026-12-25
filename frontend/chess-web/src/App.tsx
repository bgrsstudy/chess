import { Link, Route, Routes } from 'react-router-dom';

function Layout({ children }: { children: React.ReactNode }) {
  return (
    <div className="min-h-screen flex flex-col bg-[#121212] text-[#F5F5F0]">
      <header className="border-b border-[#2A2A2A] bg-[#181818]/90 backdrop-blur">
        <div className="mx-auto flex max-w-6xl items-center justify-between px-4 py-4 sm:px-6">
          <Link to="/" className="flex items-center gap-2 text-lg font-semibold tracking-wider text-[#D4AF37]">
            <span aria-hidden="true">♔</span>
            <span>CHESS</span>
          </Link>
          <nav className="flex items-center gap-4 text-sm text-[#C8C8C0]">
            <Link to="/" className="hover:text-[#D4AF37] transition-colors">Home</Link>
            <Link to="/dashboard" className="hover:text-[#D4AF37] transition-colors">Dashboard</Link>
            <Link to="/login" className="hover:text-[#D4AF37] transition-colors">Login</Link>
            <Link
              to="/register"
              className="rounded border border-[#D4AF37]/60 px-3 py-1.5 text-[#D4AF37] hover:bg-[#D4AF37]/10 transition-colors"
            >
              Register
            </Link>
          </nav>
        </div>
      </header>
      <main className="mx-auto w-full max-w-6xl flex-1 px-4 py-12 sm:px-6">{children}</main>
      <footer className="border-t border-[#2A2A2A] py-6 text-center text-xs text-[#8A8A80]">
        CHESS — Phase 0 Foundation
      </footer>
    </div>
  );
}

function HomePage() {
  return (
    <section className="mx-auto max-w-3xl text-center py-10">
      <p className="mb-3 text-xs font-medium uppercase tracking-[0.25em] text-[#D4AF37]">
        Online Multiplayer Chess
      </p>
      <h1 className="text-4xl font-bold tracking-tight sm:text-5xl">
        Classic strategy, built for modern play.
      </h1>
      <p className="mt-5 text-base text-[#A8A8A0] sm:text-lg">
        A refined charcoal-and-gold foundation ready for real-time Human vs Human matches,
        secure authentication, and server-side AI analysis in upcoming phases.
      </p>
      <div className="mt-8 flex flex-wrap justify-center gap-4">
        <Link
          to="/register"
          className="rounded bg-[#D4AF37] px-6 py-2.5 text-sm font-semibold text-[#121212] hover:bg-[#E0BE52] transition-colors"
        >
          Get Started
        </Link>
        <Link
          to="/login"
          className="rounded border border-[#3A3A3A] px-6 py-2.5 text-sm font-semibold text-[#F5F5F0] hover:border-[#D4AF37]/60 hover:text-[#D4AF37] transition-colors"
        >
          Sign In
        </Link>
      </div>
    </section>
  );
}

function PlaceholderPage({ title, description }: { title: string; description: string }) {
  return (
    <section className="mx-auto max-w-md rounded-lg border border-[#2A2A2A] bg-[#181818] p-8">
      <h1 className="text-2xl font-semibold text-[#D4AF37]">{title}</h1>
      <p className="mt-3 text-sm text-[#A8A8A0]">{description}</p>
      <div className="mt-6 rounded border border-dashed border-[#3A3A3A] bg-[#121212] p-4 text-xs text-[#8A8A80]">
        Phase 0 UI shell — authentication and backend integration arrive in Phase 1.
      </div>
    </section>
  );
}

function NotFoundPage() {
  return (
    <section className="mx-auto max-w-md py-16 text-center">
      <p className="text-sm font-medium uppercase tracking-[0.2em] text-[#D4AF37]">404</p>
      <h1 className="mt-2 text-3xl font-bold">Page Not Found</h1>
      <p className="mt-3 text-sm text-[#A8A8A0]">
        The requested square does not exist on this board.
      </p>
      <Link
        to="/"
        className="mt-6 inline-block rounded border border-[#D4AF37]/60 px-5 py-2 text-sm text-[#D4AF37] hover:bg-[#D4AF37]/10 transition-colors"
      >
        Return Home
      </Link>
    </section>
  );
}

export default function App() {
  return (
    <Layout>
      <Routes>
        <Route path="/" element={<HomePage />} />
        <Route
          path="/login"
          element={
            <PlaceholderPage
              title="Login"
              description="Sign in to access your chess rooms and match history."
            />
          }
        />
        <Route
          path="/register"
          element={
            <PlaceholderPage
              title="Register"
              description="Create a new player account to join online matches."
            />
          }
        />
        <Route
          path="/dashboard"
          element={
            <PlaceholderPage
              title="Dashboard"
              description="Your upcoming games, ratings, and practice modes will appear here."
            />
          }
        />
        <Route path="*" element={<NotFoundPage />} />
      </Routes>
    </Layout>
  );
}
