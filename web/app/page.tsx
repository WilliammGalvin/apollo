"use client";
import { useState } from 'react';

const API = "http://localhost:8080/api";

function Home() {
  const [isOn, setIsOn] = useState<boolean>(false)

  const toggleButton = async () => {
    const endpoint = isOn ? "off" : "on";
    await fetch(`${API}/${endpoint}?name=lighta`);
    setIsOn(!isOn);
  }

  return <main className="bg-gray-200 w-screen h-screen flex justify-center items-center text-black">
    <div className='flex flex-col items-center p-6 rounded-lg shadow'>
      <h1 className='text-xl pb-4'><span className='text-amber-700'>Apollo</span> Dashboard</h1>
      <button onClick={toggleButton} className="bg-blue-300 rounded-xl shadow w-full py-2">
        {isOn ? "Turn off" : "Turn on"}
      </button>
    </div>
  </main>
}

export default Home;
