import type { Metadata } from "next";
import { Geist, Geist_Mono } from "next/font/google";
import { ConfirmHost } from "@/components/ui/confirm-dialog";
import "./globals.css";

const geistSans = Geist({ variable: "--font-geist-sans", subsets: ["latin"] });
const geistMono = Geist_Mono({ variable: "--font-geist-mono", subsets: ["latin"] });

export const metadata: Metadata = {
    title: "Cuedeck",
    description: "Präsentationen üben, halten und bearbeiten",
};

export default function RootLayout({ children }: LayoutProps<"/">) {
    return (
        <html lang="de" className={`${geistSans.variable} ${geistMono.variable} h-full antialiased`}>
            <body className="h-full">
                {children}
                <ConfirmHost />
            </body>
        </html>
    );
}
